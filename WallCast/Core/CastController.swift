//  CastController.swift
//  WallCast — app-level state: discovery, casting, playback polling.
//  MIT License

import AppKit
import AVFoundation
import Foundation
@preconcurrency import UserNotifications
import SwiftUI

protocol DeviceDiscovering: AnyObject {
    var onLocation: ((URL) -> Void)? { get set }
    var searchTargets: [String] { get }

    func start() throws
    func stop()
}

protocol DeviceProbing {
    func probe(address: String) async throws -> DLNADevice
}

@MainActor
protocol PlaybackSessioning: AnyObject {
    var onPlaybackUpdate: ((PlaybackState) -> Void)? { get set }
    var onPlaybackFailure: ((Error) -> Void)? { get set }
    var renderer: DLNADevice? { get }

    func castLocalFile(_ fileURL: URL, to renderer: DLNADevice) async throws -> String
    func castServerItem(_ item: MediaItem, to renderer: DLNADevice) async throws -> String
    func castRemoteURL(_ url: URL, to renderer: DLNADevice) async throws -> String
    func applySubtitleFile(_ fileURL: URL) async throws -> String
    func resumeCurrentCast(at position: TimeInterval) async throws -> String
    func play() async throws
    func pause() async throws
    func stop()
    func seek(to seconds: TimeInterval) async throws
    func setVolume(_ volume: Int) async throws
    func setMute(_ muted: Bool) async throws
    func startPolling(renderer: DLNADevice)
    func stopPolling()
    func cleanup()
    func serveLocalFile(_ fileURL: URL) throws -> URL
    func registerSubtitleWebVTT(_ text: String) throws -> URL
    func setJam(code: String?, onEnqueue: ((URL) -> Void)?)
    var jamJoinURL: URL? { get }

    var screenCastURL: URL? { get }
    func startScreenStream() throws
    func stopScreenStream()
    func writeScreenPackets(_ data: Data)
}

// Default no-ops — test stubs that only override media cast methods still compile.
extension PlaybackSessioning {
    var screenCastURL: URL? { nil }
    func startScreenStream() throws {}
    func stopScreenStream() {}
    func writeScreenPackets(_ data: Data) {}
}

protocol SlideshowSleeping {
    func sleep(for seconds: TimeInterval) async
}

struct TaskSlideshowSleeper: SlideshowSleeping {
    func sleep(for seconds: TimeInterval) async {
        let nanoseconds = UInt64(seconds * 1_000_000_000)
        try? await Task.sleep(nanoseconds: nanoseconds)
    }
}

/// A renderer that can receive a screen cast stream.
enum CastTarget: Equatable, Hashable {
    case dlna(DLNADevice)
    case chromecast(ChromecastDevice)
    #if !MAS_BUILD
    case airPlay(AirPlayDevice)
    #endif

    var displayName: String {
        switch self {
        case .dlna(let d):       return d.friendlyName
        case .chromecast(let d): return d.friendlyName
        #if !MAS_BUILD
        case .airPlay(let d):    return d.friendlyName
        #endif
        }
    }
}

@MainActor
final class CastController: ObservableObject {
    @Published private(set) var deviceList = DeviceList()
    @Published var isDiscovering = false
    @Published var selectedRenderer: DLNADevice?
    @Published var preferredRendererID: String?
    @Published var playback = PlaybackState()
    @Published var nowCastingTitle: String = "" {
        didSet {
            NSApplication.shared.dockTile.badgeLabel = nowCastingTitle.isEmpty ? nil : "▶"
            if nowCastingTitle.isEmpty {
                if let a = castingActivity { ProcessInfo.processInfo.endActivity(a); castingActivity = nil }
            } else if castingActivity == nil {
                castingActivity = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "WallCast is casting")
            }
        }
    }
    private var castingActivity: NSObjectProtocol?
    @Published private(set) var upNext = UpNext() {
        didSet { saveRecoveryState() }
    }
    @Published var lastError: String? {
        didSet {
            // Every user-facing error lands in Diagnostics, so "copy the report"
            // always contains what the banner actually said — no blind spots.
            if let lastError, !lastError.isEmpty, lastError != oldValue {
                diagnostics.recordFailure(title: "Needs attention", detail: lastError)
            }
        }
    }
    @Published var diagnostics = DiagnosticsReport()
    @Published var openSubtitlesSettings: OpenSubtitlesSettings
    @Published var subtitle = SubtitleState()
    @Published var subtitleOffset: Double = 0
    private var lastDownloadedSubtitle: DownloadedSubtitle?
    /// The currently-loaded subtitle local file URL; used to serve WebVTT to Chromecast.
    private var loadedSubtitleFileURL: URL?
    @Published var openSubtitlesPassword = ""
    @Published var playbackRecovery: PlaybackRecovery?
    @Published var autocastEnabled = true
    @Published private(set) var sleepTimerEndDate: Date?
    @Published private(set) var recentlyCast: [PlaybackQueueEntry] = []
    @Published private(set) var savedPlaylists: [SavedPlaylist] = []
    @Published private(set) var deviceAliases: [String: String] = [:]
    @Published private(set) var pinnedDeviceIDs: Set<String> = []
    @Published var castLinkPromptRequested = false
    @Published var jamEnabled = false
    @Published private(set) var jamCode = ""
    @Published private(set) var jamJoinURL: URL?
    @Published private(set) var chromecasts: [ChromecastDevice] = []
    #if !MAS_BUILD
    @Published private(set) var airPlayDevices: [AirPlayDevice] = []
    #else
    var airPlayDevices: [AirPlayDevice] { [] }
    #endif

    private let discoverer: any DeviceDiscovering
    private let deviceProbe: any DeviceProbing
    private let castingSession: any PlaybackSessioning
    private let persistence: WallCastPersistence
    private let openSubtitlesSettingsStore: any OpenSubtitlesSettingsStore
    private let openSubtitlesCredentialStore: any OpenSubtitlesCredentialStore
    private let openSubtitlesClient: OpenSubtitlesClient
    private let slideshowSleeper: any SlideshowSleeping
    private let discoverySettleDelayNanoseconds: UInt64
    private var isAdvancingQueue = false
    /// Security-scoped bookmark data for local file entries (keyed by entry UUID).
    private var localFileBookmarks: [UUID: Data] = [:]
    /// Resolved URLs with an active security scope (keyed by entry UUID); stopped when entries are removed.
    private var activeBookmarkURLs: [UUID: URL] = [:]
    private var nowPlayingManager: NowPlayingManager?
    private var userStoppedPlayback = false
    private var positionMemory: [String: TimeInterval] = [:]
    private var slideshowTask: Task<Void, Never>?
    private var discoveryTask: Task<Void, Never>?

    private let chromecastDiscovery = ChromecastDiscovery()
    @Published private(set) var activeChromecastDevice: ChromecastDevice?
    private var activeChromecastSession: ChromecastSession?
    #if !MAS_BUILD
    private let airPlayDiscovery    = AirPlayDiscovery()
    @Published private(set) var activeAirPlayDevice: AirPlayDevice?
    private var activeAirPlaySession: AirPlaySession?
    #endif
    private var sleepTimerTask: Task<Void, Never>?

    // Screen cast
    @Published private(set) var screenCastState: ScreenCastState = .idle
    private var activeScreenCastSession: ScreenCastSession?

    /// Settable forwarder so fixtures/tests keep using `devices` while the
    /// collection rules live in DeviceList.
    var devices: [DLNADevice] {
        get { deviceList.devices }
        set { deviceList.replaceAll(newValue) }
    }
    var renderers: [DLNADevice] { deviceList.renderers }
    var servers: [DLNADevice] { deviceList.servers }
    /// True when any castable device is visible — DLNA, Chromecast, or AirPlay.
    /// The device list's "No devices found yet" state keys off this, not just DLNA.
    var hasAnyCastTarget: Bool {
        if !devices.isEmpty || !chromecasts.isEmpty { return true }
        #if !MAS_BUILD
        if !airPlayDevices.isEmpty { return true }
        #endif
        return false
    }
    var rendererSelection: RendererSelection {
        RendererSelection(renderers: renderers, preferredRendererID: preferredRendererID)
    }
    /// Read-only views of the Up Next engine's state for SwiftUI and tests.
    var playbackQueue: PlaybackQueue { upNext.queue }
    var photoSlideshow: PhotoSlideshow { upNext.slideshow }
    var isShowingPhoto: Bool {
        upNext.currentIsImage && !nowCastingTitle.isEmpty
    }
    var canControlPhotoSlideshow: Bool {
        guard isShowingPhoto else { return false }
        return photoSlideshow.hasDeck
            || photoSlideshow.isEnabled
            || playbackQueue.entries.contains { $0.mediaKind == .image }
            || playbackQueue.isLooping
    }
    var photoSlideshowPositionLabel: String? { photoSlideshow.positionLabel }
    var canShowPreviousPhoto: Bool { photoSlideshow.canMovePrevious(looping: playbackQueue.isLooping) }
    var canShowNextPhoto: Bool { photoSlideshow.canMoveNext(looping: playbackQueue.isLooping) }
    var visibleQueueEntries: [PlaybackQueueEntry] {
        guard isShowingPhoto, photoSlideshow.hasDeck else { return playbackQueue.entries }
        let deckIDs = photoSlideshow.deckEntryIDs
        return playbackQueue.entries.filter { !deckIDs.contains($0.id) }
    }
    var bestSubtitleResult: OpenSubtitlesSubtitle? { subtitle.bestResult }

    /// Forwarders so views and tests keep their existing field names while the
    /// subtitle display state lives in one value (see SubtitleState).
    var subtitleSearchQuery: String {
        get { subtitle.searchQuery } set { subtitle.searchQuery = newValue }
    }
    var subtitleResults: [OpenSubtitlesSubtitle] {
        get { subtitle.results } set { subtitle.results = newValue }
    }
    var subtitleSearchError: String? {
        get { subtitle.searchError } set { subtitle.searchError = newValue }
    }
    var subtitleSearchHasRun: Bool {
        get { subtitle.searchHasRun } set { subtitle.searchHasRun = newValue }
    }
    var isSearchingSubtitles: Bool {
        get { subtitle.isSearching } set { subtitle.isSearching = newValue }
    }
    var isLoadingSubtitle: Bool {
        get { subtitle.isLoading } set { subtitle.isLoading = newValue }
    }
    var loadingSubtitleID: String? {
        get { subtitle.loadingID } set { subtitle.loadingID = newValue }
    }
    var loadedSubtitleName: String? {
        get { subtitle.loadedName } set { subtitle.loadedName = newValue }
    }
    var subtitleLoadError: String? {
        get { subtitle.loadError } set { subtitle.loadError = newValue }
    }
    var openSubtitlesQuotaMessage: String? {
        get { subtitle.quotaMessage } set { subtitle.quotaMessage = newValue }
    }

    init(
        persistence: WallCastPersistence = WallCastPersistence(),
        openSubtitlesSettingsStore: any OpenSubtitlesSettingsStore = UserDefaultsOpenSubtitlesSettingsStore(),
        openSubtitlesCredentialStore: any OpenSubtitlesCredentialStore = KeychainOpenSubtitlesCredentialStore(),
        openSubtitlesClient: OpenSubtitlesClient = OpenSubtitlesClient(),
        discoverer: any DeviceDiscovering = SSDPDiscoverer(),
        deviceProbe: any DeviceProbing = DeviceProbe(),
        castingSession: (any PlaybackSessioning)? = nil,
        slideshowSleeper: any SlideshowSleeping = TaskSlideshowSleeper(),
        discoverySettleDelayNanoseconds: UInt64 = 6_000_000_000,
        startsBonjourDiscovery: Bool = true
    ) {
        self.persistence = persistence
        self.openSubtitlesSettingsStore = openSubtitlesSettingsStore
        self.openSubtitlesCredentialStore = openSubtitlesCredentialStore
        self.openSubtitlesClient = openSubtitlesClient
        self.discoverer = discoverer
        self.deviceProbe = deviceProbe
        self.castingSession = castingSession ?? CastingSession()
        self.slideshowSleeper = slideshowSleeper
        self.discoverySettleDelayNanoseconds = discoverySettleDelayNanoseconds
        let saved = persistence.load()
        openSubtitlesSettings = openSubtitlesSettingsStore.load()
        openSubtitlesPassword = openSubtitlesCredentialStore.loadPassword(for: openSubtitlesSettings.username)
        devices = saved.manualDevices
        preferredRendererID = saved.preferredRendererID
        if var savedUpNext = saved.upNext, !savedUpNext.queue.entries.isEmpty {
            // Resolve security-scoped bookmarks for local file entries; drop entries whose
            // bookmarks have expired or whose files are no longer accessible.
            var resolvedEntries: [PlaybackQueueEntry] = []
            for entry in savedUpNext.queue.entries {
                if case .localFile = entry.source {
                    guard let data = saved.localFileBookmarks[entry.id.uuidString],
                          let resolvedURL = resolveBookmark(data, for: entry.id) else {
                        continue   // file no longer accessible — drop entry silently
                    }
                    resolvedEntries.append(PlaybackQueueEntry(id: entry.id, localFile: resolvedURL))
                } else {
                    resolvedEntries.append(entry)
                }
            }
            savedUpNext.restoreEntries(resolvedEntries)
            if !savedUpNext.queue.entries.isEmpty {
                upNext = savedUpNext
                let localRestored = resolvedEntries.filter { if case .localFile = $0.source { return true }; return false }
                if !localRestored.isEmpty {
                    loadLocalFileDurations(localRestored)
                    loadVideoThumbnails(localRestored.filter { $0.mediaKind == .video })
                }
            }
        }
        // Re-hydrate localFileBookmarks for entries that were successfully resolved.
        for (uuidString, data) in saved.localFileBookmarks {
            if let uuid = UUID(uuidString: uuidString) { localFileBookmarks[uuid] = data }
        }
        recentlyCast = saved.recentlyCast
        positionMemory = saved.positionMemory
        savedPlaylists = saved.savedPlaylists
        deviceAliases = saved.deviceAliases
        pinnedDeviceIDs = saved.pinnedDeviceIDs
        diagnostics.updateDeviceCounts(devices)

        discoverer.onLocation = { [weak self] location in
            self?.handleDiscovered(location: location)
        }
        self.castingSession.onPlaybackUpdate = { [weak self] state in
            self?.handlePlaybackUpdate(state)
        }
        self.castingSession.onPlaybackFailure = { [weak self] error in
            self?.handlePlaybackFailure(error)
        }
        chromecastDiscovery.onDevicesChanged = { [weak self] devices in
            self?.chromecasts = devices
            self?.diagnostics.updateChromecastCount(devices.count)
        }
        chromecastDiscovery.onBrowseError = { [weak self] message in
            self?.diagnostics.recordFailure(title: "Chromecast search blocked", detail: message)
        }
        // UI-test fixtures pass false so real LAN Chromecasts/AirPlay devices
        // can't leak into deterministic empty-discovery scenarios.
        if startsBonjourDiscovery {
            chromecastDiscovery.start()
        }
        #if !MAS_BUILD
        airPlayDiscovery.onDevicesChanged = { [weak self] devices in
            self?.airPlayDevices = devices
        }
        if startsBonjourDiscovery {
            airPlayDiscovery.start()
        }
        #endif
        nowPlayingManager = NowPlayingManager(controller: self)
    }

    // MARK: - Discovery

    func refresh() {
        discoveryTask?.cancel()
        deviceList.beginScan()
        diagnostics.startScan(searchTargets: discoverer.searchTargets)
        diagnostics.updateDeviceCounts(devices)
        isDiscovering = true
        do {
            try discoverer.start()
        } catch {
            isDiscovering = false
            lastError = "Could not start network discovery: \(error.localizedDescription)"
            diagnostics.recordFailure(title: "Discovery failed", detail: error.localizedDescription)
            return
        }
        discoveryTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.discoverySettleDelayNanoseconds)
            guard !Task.isCancelled else { return }
            self.discoverer.stop()
            self.isDiscovering = false
            self.diagnostics.finishScan(devices: self.devices)
        }
    }

    /// Pain-point fix: manual fallback when SSDP discovery fails.
    /// Accepts an IP/host or a device setup URL.
    func addManually(address: String) async {
        do {
            let device = try await deviceProbe.probe(address: address)
            upsert(device)
            diagnostics.recordManualAdd(address: address, succeeded: true, detail: device.friendlyName)
        } catch {
            let message = ManualAddCopy.failureMessage(for: address)
            lastError = message
            diagnostics.recordManualAdd(address: address, succeeded: false, detail: message)
        }
    }

    private func handleDiscovered(location: URL) {
        guard deviceList.shouldLoad(location: location) else { return }
        diagnostics.recordLocation(location)
        Task {
            do {
                let device = try await DeviceDescriptionLoader.load(from: location)
                self.diagnostics.recordDescriptionLoaded(location: location, device: device)
                self.upsert(device)
            } catch {
                self.diagnostics.recordDescriptionFailed(location: location, error: error)
            }
        }
    }

    private func upsert(_ device: DLNADevice) {
        deviceList.upsert(device)
        diagnostics.updateDeviceCounts(devices)
        saveRecoveryState()
        if AutocastPolicy.shouldAutoResume(recovery: playbackRecovery, rediscovered: device, enabled: autocastEnabled) {
            Task { await resumePlayback() }
        }
    }

    // MARK: - Casting

    /// Cast a local file by serving it over the embedded HTTP server.
    @discardableResult
    func castLocalFile(_ fileURL: URL, to renderer: DLNADevice) async -> Bool {
        let entry = PlaybackQueueEntry(localFile: fileURL)
        storeBookmark(for: fileURL, entryID: entry.id)
        return await cast(entry, to: renderer)
    }

    @discardableResult
    func castLocalFiles(_ fileURLs: [URL], to renderer: DLNADevice) async -> Bool {
        let entries = fileURLs.map { PlaybackQueueEntry(localFile: $0) }
        for entry in entries {
            if case .localFile(let url) = entry.source { storeBookmark(for: url, entryID: entry.id) }
        }
        guard let first = entries.first else { return false }
        let upcoming = Array(entries.dropFirst())

        if nowCastingTitle.isEmpty {
            upNext.beginSelection(first: first, upcoming: upcoming)
            return await cast(first, to: renderer)
        }

        upNext.enqueue(contentsOf: entries)
        if upNext.appendPhotosIfContinuingDeck(entries) {
            scheduleSlideshowTick()
        }
        return true
    }

    /// Cast an item that lives on a DLNA media server (no local serving needed).
    @discardableResult
    func castServerItem(_ item: MediaItem, to renderer: DLNADevice) async -> Bool {
        await cast(PlaybackQueueEntry(serverItem: item), to: renderer)
    }

    @discardableResult
    func castRemoteURL(_ url: URL, to renderer: DLNADevice) async -> Bool {
        await cast(PlaybackQueueEntry(remoteURL: url), to: renderer)
    }

    // MARK: - Chromecast

    /// Cast the given entry to a Chromecast device via CASTV2.
    /// Reuses an active session if already connected to the same device.
    func castViaChromecast(_ entry: PlaybackQueueEntry, to device: ChromecastDevice) async {
        if activeChromecastDevice != device {
            activeChromecastSession?.disconnect()
            let session = ChromecastSession(device: device)
            activeChromecastDevice = device
            activeChromecastSession = session

            session.onStateChanged = { [weak self] state in
                guard let self else { return }
                switch state {
                case .playing:
                    playback.transportState = "PLAYING"
                case .paused:
                    playback.transportState = "PAUSED_PLAYBACK"
                case .stopped, .idle:
                    playback.transportState = "STOPPED"
                    nowCastingTitle = ""
                case .failed(let msg):
                    lastError = "Chromecast: \(msg)"
                    diagnostics.recordFailure(title: "Chromecast session failed", detail: msg)
                    nowCastingTitle = ""
                default:
                    break
                }
            }
            session.onPosition = { [weak self] pos in
                self?.playback.position = pos
            }
            session.onFinished = { [weak self] in
                guard let self else { return }
                Task { await self.advanceQueueIfNeeded() }
            }

            do {
                _ = try await session.connect()
            } catch is CancellationError {
                // The user disconnected while the session was still connecting
                // (e.g. Disconnect during a slow receiver launch) — their own
                // action, not an error worth a banner.
                activeChromecastSession = nil; activeChromecastDevice = nil
                return
            } catch {
                lastError = "Chromecast connect: \(error.localizedDescription)"
                activeChromecastSession = nil; activeChromecastDevice = nil
                return
            }
        }

        // Resolve a URL the Chromecast can reach.
        let url: URL
        let contentType: String
        let title: String

        switch entry.source {
        case .remoteURL(let u):
            url = u
            contentType = MediaResourceDescriptor.mimeType(forExtension: u.pathExtension)
            title = entry.title.isEmpty ? u.lastPathComponent : entry.title
        case .serverItem(let item):
            guard let resourceURL = item.resourceURL else {
                lastError = "This server item has no playable URL."
                return
            }
            url = resourceURL
            // protocolInfo is "http-get:*:<mimeType>:*"; fall back to extension.
            let parsedMIME = item.protocolInfo.flatMap { pi -> String? in
                let parts = pi.split(separator: ":"); return parts.count >= 3 ? String(parts[2]) : nil
            } ?? MediaResourceDescriptor.mimeType(forExtension: resourceURL.pathExtension)
            contentType = parsedMIME
            title = item.title
        case .localFile(let fileURL):
            // Serve the file via the DLNA file server so Chromecast can reach it.
            guard let servedURL = try? castingSession.serveLocalFile(fileURL) else {
                lastError = "Could not serve local file to Chromecast."
                return
            }
            url = servedURL
            contentType = MediaResourceDescriptor.mimeType(forExtension: fileURL.pathExtension)
            title = entry.title.isEmpty ? fileURL.lastPathComponent : entry.title
        }

        // Convert any loaded subtitle to WebVTT and serve it so Chromecast can fetch it.
        var servedSubtitleURL: URL?
        if let subtitleFile = loadedSubtitleFileURL,
           let srtText = try? String(contentsOf: subtitleFile, encoding: .utf8) {
            let vtt = SRTtoWebVTT.convert(srtText)
            servedSubtitleURL = try? castingSession.registerSubtitleWebVTT(vtt)
        }

        do {
            try await activeChromecastSession?.load(url: url, contentType: contentType, title: title,
                                                    subtitleURL: servedSubtitleURL)
            nowCastingTitle = title
            upNext.didCast(entry)
            recordRecentCast(entry)
        } catch is CancellationError {
            // Disconnected mid-load by the user — silent, same as connect.
        } catch {
            lastError = "Chromecast load: \(error.localizedDescription)"
        }
    }

    func disconnectChromecast() {
        activeChromecastSession?.disconnect()
        activeChromecastSession = nil
        activeChromecastDevice = nil
        nowCastingTitle = ""
        playback.transportState = "STOPPED"
    }

    /// Testing seam — injects discovered Chromecasts as if mDNS reported them,
    /// so unit tests can exercise Chromecast target fallback without a network.
    func setDiscoveredChromecastsForTesting(_ devices: [ChromecastDevice]) {
        chromecasts = devices
    }

    // MARK: - AirPlay casting

    #if !MAS_BUILD
    /// Cast the given entry to an AirPlay device.
    /// Reuses an active session if already targeting the same device.
    func castViaAirPlay(_ entry: PlaybackQueueEntry, to device: AirPlayDevice) async {
        if activeAirPlayDevice != device {
            activeAirPlaySession?.disconnect()
            let session = AirPlaySession(device: device)
            activeAirPlayDevice = device
            activeAirPlaySession = session

            session.onStateChanged = { [weak self] state in
                guard let self else { return }
                switch state {
                case .playing:
                    playback.transportState = "PLAYING"
                case .paused:
                    playback.transportState = "PAUSED_PLAYBACK"
                case .stopped, .idle:
                    playback.transportState = "STOPPED"
                    nowCastingTitle = ""
                case .failed(let msg):
                    lastError = "AirPlay: \(msg)"
                    nowCastingTitle = ""
                }
            }
            session.onPosition = { [weak self] pos in
                self?.playback.position = pos
            }
        }

        let url: URL
        let title: String

        switch entry.source {
        case .remoteURL(let u):
            url = u
            title = entry.title.isEmpty ? u.lastPathComponent : entry.title
        case .serverItem(let item):
            guard let resourceURL = item.resourceURL else {
                lastError = "This server item has no playable URL."
                return
            }
            url = resourceURL
            title = item.title
        case .localFile(let fileURL):
            guard let servedURL = try? castingSession.serveLocalFile(fileURL) else {
                lastError = "Could not serve local file to AirPlay."
                return
            }
            url = servedURL
            title = entry.title.isEmpty ? fileURL.lastPathComponent : entry.title
        }

        do {
            try await activeAirPlaySession?.play(url: url, title: title)
            nowCastingTitle = title
            upNext.didCast(entry)
            recordRecentCast(entry)
        } catch {
            lastError = "AirPlay: \(error.localizedDescription)"
        }
    }

    func disconnectAirPlay() {
        Task { await activeAirPlaySession?.stop() }
        activeAirPlaySession = nil
        activeAirPlayDevice = nil
        nowCastingTitle = ""
        playback.transportState = "STOPPED"
    }
    #endif // !MAS_BUILD

    // MARK: - Screen cast

    /// Start capturing screen/window and push the live MPEG-TS stream to one or
    /// more renderer targets simultaneously. Stops any existing screen cast first.
    func startScreenCast(source: ScreenCastSource, to targets: [CastTarget]) async {
        stopScreenCast()

        let session = ScreenCastSession()
        activeScreenCastSession = session
        screenCastState = .starting

        session.onStateChanged = { [weak self] state in
            Task { @MainActor in self?.screenCastState = state }
        }
        session.onPackets = { [weak self] data in
            self?.castingSession.writeScreenPackets(data)
        }

        do {
            try castingSession.startScreenStream()
        } catch {
            screenCastState = .failed("Server error: \(error.localizedDescription)")
            return
        }

        guard let streamURL = castingSession.screenCastURL else {
            screenCastState = .failed("Could not determine stream URL.")
            castingSession.stopScreenStream()
            return
        }

        do {
            try await session.start(source: source)
        } catch {
            screenCastState = .failed(error.localizedDescription)
            castingSession.stopScreenStream()
            activeScreenCastSession = nil
            return
        }

        nowCastingTitle = "Screen Cast"

        let entry = PlaybackQueueEntry(remoteURL: streamURL, title: "Screen Cast")
        for target in targets {
            switch target {
            case .dlna(let renderer):
                _ = try? await castingSession.castRemoteURL(streamURL, to: renderer)
            case .chromecast(let device):
                await castViaChromecast(entry, to: device)
            #if !MAS_BUILD
            case .airPlay(let device):
                await castViaAirPlay(entry, to: device)
            #endif
            }
        }
    }

    /// Stop the active screen cast and release capture resources.
    func stopScreenCast() {
        activeScreenCastSession?.stop()
        activeScreenCastSession = nil
        castingSession.stopScreenStream()
        if screenCastState != .idle { screenCastState = .idle }
        if nowCastingTitle == "Screen Cast" { nowCastingTitle = "" }
    }

    /// Cast or enqueue a pasted media link — or an M3U/IPTV playlist. A single
    /// direct link casts now (or joins Up Next while casting); pasted playlist
    /// text imports every channel. Adds to Up Next while something is already
    /// casting; otherwise casts to the preferred/first renderer.
    func castRemoteLink(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isUnsupportedProviderURL(trimmed) {
            lastError = "YouTube and similar sites use encrypted streaming — WallCast can't cast them. Paste a direct .mp4, .mkv, or .m3u8 URL instead."
            return
        }
        // .m3u URL: fetch and parse as IPTV playlist
        if let url = URL(string: trimmed),
           url.pathExtension.lowercased() == "m3u",
           url.scheme == "http" || url.scheme == "https" {
            fetchAndImportM3UURL(url)
            return
        }
        if let url = RemoteMediaURL.parse(trimmed) {
            enqueueOrCast([PlaybackQueueEntry(remoteURL: url)])
            return
        }
        let channels = M3UPlaylist.parse(trimmed)
        guard !channels.isEmpty else {
            lastError = "That doesn't look like a media link or playlist. Paste a direct http(s) URL or an M3U/IPTV playlist."
            return
        }
        importPlaylist(channels)
    }

    private func fetchAndImportM3UURL(_ url: URL) {
        Task { @MainActor in
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    lastError = "Could not fetch playlist from \(url.host ?? url.absoluteString) — server returned an error."
                    return
                }
                let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
                let channels = M3UPlaylist.parse(text)
                if channels.isEmpty {
                    enqueueOrCast([PlaybackQueueEntry(remoteURL: url)])
                } else {
                    importPlaylist(channels)
                }
            } catch {
                lastError = "Could not fetch playlist: \(error.localizedDescription)"
            }
        }
    }

    private func isUnsupportedProviderURL(_ text: String) -> Bool {
        guard let url = URL(string: text), let host = url.host?.lowercased() else { return false }
        let blocked = ["youtube.com", "youtu.be", "music.youtube.com",
                       "netflix.com", "disneyplus.com", "hulu.com",
                       "primevideo.com", "hbomax.com", "max.com", "twitch.tv"]
        return blocked.contains(where: { host == $0 || host.hasSuffix(".\($0)") })
    }

    /// Enqueue every channel from a parsed M3U/IPTV playlist, preserving names.
    @discardableResult
    func importPlaylist(_ channels: [M3UPlaylist.Entry]) -> Int {
        let entries = channels.map { PlaybackQueueEntry(remoteURL: $0.url, title: $0.title) }
        enqueueOrCast(entries)
        return entries.count
    }

    /// Cast the first entry now if idle and a renderer exists; queue the rest.
    /// While already casting, everything goes to Up Next.
    private func enqueueOrCast(_ entries: [PlaybackQueueEntry]) {
        guard let first = entries.first else { return }
        if !nowCastingTitle.isEmpty {
            entries.forEach { upNext.enqueue($0) }
        } else if let renderer = selectedRenderer ?? renderers.first {
            entries.dropFirst().forEach { upNext.enqueue($0) }
            Task { await self.cast(first, to: renderer) }
        } else if let device = activeChromecastDevice ?? chromecasts.first {
            entries.dropFirst().forEach { upNext.enqueue($0) }
            Task { await self.castViaChromecast(first, to: device) }
        } else {
            entries.forEach { upNext.enqueue($0) }
            lastError = entries.count > 1
                ? "Added \(entries.count) to Up Next. Add a TV or projector to start casting."
                : "Add a TV or projector first, then cast your link."
        }
    }

    @Published private(set) var videoThumbnails: [UUID: NSImage] = [:]

    func enqueueItems(_ entries: [PlaybackQueueEntry]) {
        entries.forEach { upNext.enqueue($0) }
        let localEntries = entries.filter { if case .localFile = $0.source { return true }; return false }
        for entry in localEntries {
            if case .localFile(let url) = entry.source { storeBookmark(for: url, entryID: entry.id) }
        }
        saveRecoveryState()
        if !localEntries.isEmpty {
            loadLocalFileDurations(localEntries)
            loadVideoThumbnails(localEntries.filter { $0.mediaKind == .video })
        }
    }

    private func loadLocalFileDurations(_ entries: [PlaybackQueueEntry]) {
        for entry in entries {
            guard case .localFile(let url) = entry.source else { continue }
            let entryID = entry.id
            let isAudio = entry.mediaKind == .audio
            Task.detached(priority: .utility) { [weak self] in
                let asset = AVURLAsset(url: url)
                if let cmDuration = try? await asset.load(.duration) {
                    let seconds = CMTimeGetSeconds(cmDuration)
                    if seconds > 0 {
                        await MainActor.run { [weak self] in
                            self?.upNext.setDuration(seconds, for: entryID)
                        }
                    }
                }
                if isAudio {
                    let meta = try? await asset.load(.commonMetadata)
                    var parts: [String] = []
                    if let titleItem = meta?.first(where: { $0.commonKey == .commonKeyTitle }),
                       let t = try? await titleItem.load(.stringValue), !t.isEmpty {
                        parts.append(t)
                    }
                    if let artistItem = meta?.first(where: { $0.commonKey == .commonKeyArtist }),
                       let a = try? await artistItem.load(.stringValue), !a.isEmpty {
                        parts.append(a)
                    }
                    if !parts.isEmpty {
                        let displayTitle = parts.joined(separator: " — ")
                        await MainActor.run { [weak self] in
                            self?.upNext.setTitle(displayTitle, for: entryID)
                        }
                    }
                }
            }
        }
    }

    private func loadVideoThumbnails(_ entries: [PlaybackQueueEntry]) {
        for entry in entries {
            guard case .localFile(let url) = entry.source else { continue }
            let entryID = entry.id
            Task.detached(priority: .background) {
                let asset = AVURLAsset(url: url)
                let gen = AVAssetImageGenerator(asset: asset)
                gen.appliesPreferredTrackTransform = true
                gen.maximumSize = CGSize(width: 80, height: 80)
                let time = CMTime(seconds: 1, preferredTimescale: 600)
                guard let cgImage = try? await gen.image(at: time).image else { return }
                let thumb = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
                await MainActor.run { [weak self] in self?.videoThumbnails[entryID] = thumb }
            }
        }
    }

    // MARK: - Saved playlists

    /// Save the current Up Next queue entries that have remote URLs as a named playlist.
    /// Returns the count of entries saved, or 0 if the queue has no remote-URL entries.
    @discardableResult
    func saveQueueAsPlaylist(name: String) -> Int {
        let channels: [M3UPlaylist.Entry] = upNext.queue.entries.compactMap { entry in
            guard case .remoteURL(let url) = entry.source else { return nil }
            return M3UPlaylist.Entry(title: entry.displayTitle, url: url)
        }
        guard !channels.isEmpty else { return 0 }
        savePlaylist(name: name, sourceURL: nil, channels: channels)
        return channels.count
    }

    func savePlaylist(name: String, sourceURL: URL?, channels: [M3UPlaylist.Entry]) {
        let playlist = SavedPlaylist(name: name, sourceURL: sourceURL, channels: channels)
        savedPlaylists.append(playlist)
        saveRecoveryState()
    }

    func deletePlaylist(_ id: UUID) {
        savedPlaylists.removeAll { $0.id == id }
        saveRecoveryState()
    }

    func movePlaylists(from source: IndexSet, to destination: Int) {
        savedPlaylists.move(fromOffsets: source, toOffset: destination)
        saveRecoveryState()
    }

    // MARK: - Device aliases

    func setAlias(_ alias: String, for device: DLNADevice) {
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == device.friendlyName {
            deviceAliases.removeValue(forKey: device.id)
        } else {
            deviceAliases[device.id] = trimmed
        }
        saveRecoveryState()
    }

    func displayName(for device: DLNADevice) -> String {
        deviceAliases[device.id] ?? device.friendlyName
    }

    func togglePin(for device: DLNADevice) {
        if pinnedDeviceIDs.contains(device.id) {
            pinnedDeviceIDs.remove(device.id)
        } else {
            pinnedDeviceIDs.insert(device.id)
        }
        saveRecoveryState()
    }

    func isPinned(_ device: DLNADevice) -> Bool {
        pinnedDeviceIDs.contains(device.id)
    }

    func refreshPlaylist(_ playlist: SavedPlaylist) async throws -> SavedPlaylist {
        guard let url = playlist.sourceURL else {
            throw WallCastError.badResponse("No source URL — playlist was imported from a local file.")
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw WallCastError.badResponse("Server returned an unexpected response.")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw WallCastError.badResponse("Could not decode the playlist file.")
        }
        let channels = M3UPlaylist.parse(text)
        guard !channels.isEmpty else {
            throw WallCastError.badResponse("The refreshed playlist contained no channels.")
        }
        var updated = playlist
        updated.channels = channels
        updated.refreshedAt = Date()
        if let index = savedPlaylists.firstIndex(where: { $0.id == playlist.id }) {
            savedPlaylists[index] = updated
        }
        saveRecoveryState()
        return updated
    }

    func enqueueServerItem(_ item: MediaItem) {
        guard item.resourceURL != nil else {
            lastError = "This item has no playable resource URL."
            return
        }
        let entry = PlaybackQueueEntry(serverItem: item)
        if nowCastingTitle.isEmpty, let renderer = selectedRenderer {
            Task { await self.cast(entry, to: renderer) }
        } else {
            upNext.enqueue(entry)
            if upNext.appendPhotosIfContinuingDeck([entry]) {
                scheduleSlideshowTick()
            }
        }
    }

    func removeQueuedItem(_ id: PlaybackQueueEntry.ID) {
        stopBookmarkAccess(for: id)   // no-op if this entry has no bookmark
        upNext.remove(id: id)
        if upNext.stopSlideshowIfNoUpcomingPhotos() {
            scheduleSlideshowTick()
        }
    }

    func clearQueue() {
        let localIDs = playbackQueue.entries.compactMap { entry -> UUID? in
            guard case .localFile = entry.source else { return nil }
            return entry.id
        }
        localIDs.forEach { stopBookmarkAccess(for: $0) }
        upNext.clear()
        if upNext.stopSlideshowIfNoUpcomingPhotos() {
            scheduleSlideshowTick()
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        upNext.moveQueueItem(from: source, to: destination)
        saveRecoveryState()
    }

    func moveQueueEntryToTop(_ id: PlaybackQueueEntry.ID) {
        let entries = playbackQueue.entries
        guard let idx = entries.firstIndex(where: { $0.id == id }), idx != 0 else { return }
        upNext.moveQueueItem(from: IndexSet(integer: idx), to: 0)
        saveRecoveryState()
    }

    func shuffleQueue() {
        upNext.shuffleQueue()
        saveRecoveryState()
    }

    func removeDuplicatesFromQueue() {
        upNext.removeDuplicates()
        saveRecoveryState()
    }

    func sortQueue(by order: UpNext.SortOrder) {
        upNext.sortQueue(by: order)
        saveRecoveryState()
    }

    func reverseQueue() {
        upNext.reverseQueue()
        saveRecoveryState()
    }

    /// Handles `wallcast://` URLs:
    ///   wallcast://cast?url=<encoded-url>    — enqueue and cast immediately
    ///   wallcast://enqueue?url=<encoded-url> — add to queue only
    func handleURLScheme(_ url: URL) {
        guard url.scheme?.lowercased() == "wallcast",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let rawURL = components.queryItems?.first(where: { $0.name == "url" })?.value,
              let mediaURL = URL(string: rawURL) else { return }

        let host = url.host?.lowercased() ?? ""
        let entry = PlaybackQueueEntry(remoteURL: mediaURL)
        switch host {
        case "cast":
            Task { await castEntry(entry) }
        case "enqueue":
            enqueueItems([entry])
        default:
            break
        }
    }

    func toggleRepeatOne() {
        upNext.toggleRepeatOne()
    }

    /// Play an upcoming Up Next entry now ("play from here"); items ahead of it
    /// are skipped.
    func playQueueEntry(_ id: PlaybackQueueEntry.ID) {
        if let renderer = selectedRenderer ?? castingSession.renderer ?? renderers.first {
            guard let entry = upNext.jumpToQueueEntry(id: id) else { return }
            Task { await self.cast(entry, to: renderer) }
        } else if let device = activeChromecastDevice ?? chromecasts.first {
            guard let entry = upNext.jumpToQueueEntry(id: id) else { return }
            Task { await self.castViaChromecast(entry, to: device) }
        }
    }

    /// Cast a previously-cast entry using the current renderer, enqueueing it if no renderer is available.
    func castEntry(_ entry: PlaybackQueueEntry) async {
        if let renderer = selectedRenderer ?? castingSession.renderer ?? renderers.first {
            _ = await cast(entry, to: renderer)
        } else if let device = activeChromecastDevice ?? chromecasts.first {
            await castViaChromecast(entry, to: device)
        } else {
            upNext.enqueue(entry)
        }
    }

    /// Turn the LAN "jam" endpoint on/off. When on, others on the same Wi-Fi can
    /// add to Up Next using the shown code (active while the file server runs —
    /// i.e. while casting). Off by default; LAN-only, no cloud relay.
    func setJamEnabled(_ enabled: Bool) {
        jamEnabled = enabled
        jamCode = enabled ? JamControl.newCode() : ""
        applyJam()
    }

    private func applyJam() {
        guard jamEnabled, !jamCode.isEmpty else {
            castingSession.setJam(code: nil, onEnqueue: nil)
            jamJoinURL = nil
            return
        }
        castingSession.setJam(code: jamCode) { [weak self] url in
            Task { @MainActor in
                self?.upNext.enqueue(PlaybackQueueEntry(remoteURL: url))
                self?.diagnostics.recordJamEnqueue(url: url)
                self?.notifyJamEnqueue(url: url)
            }
        }
        jamJoinURL = castingSession.jamJoinURL
    }

    func setLooping(_ isLooping: Bool) {
        upNext.setLooping(isLooping)
        if !isLooping {
            if upNext.stopSlideshowIfNoUpcomingPhotos() {
                scheduleSlideshowTick()
            }
        } else {
            scheduleSlideshowTick()
        }
    }

    func setPhotoSlideshowEnabled(_ isEnabled: Bool) {
        upNext.setSlideshowEnabled(isEnabled)
        scheduleSlideshowTick()
    }

    func setPhotoSlideshowInterval(_ seconds: TimeInterval) {
        upNext.setSlideshowInterval(seconds)
        scheduleSlideshowTick()
    }

    func showPreviousPhoto() {
        Task { await movePhotoSlideshow(.previous) }
    }

    func showNextPhoto() {
        Task { await movePhotoSlideshow(.next) }
    }

    private func cast(_ entry: PlaybackQueueEntry, to renderer: DLNADevice) async -> Bool {
        do {
            switch entry.source {
            case .localFile(let fileURL):
                nowCastingTitle = try await castingSession.castLocalFile(fileURL, to: renderer)
                let preferredLangs = openSubtitlesSettings.languages
                    .components(separatedBy: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                    .filter { !$0.isEmpty }
                let sidecar = SiblingSubtitleFinder.find(for: fileURL, preferredLanguages: preferredLangs)
                if let best = sidecar.first {
                    clearSubtitleStateForNewMedia()
                    await loadLocalSubtitle(best)
                } else if let query = SubtitleSearch.automaticQuery(for: fileURL, settings: openSubtitlesSettings) {
                    await searchOpenSubtitles(query: query)
                } else if entry.mediaKind == .video {
                    prepareSubtitleSearch(for: fileURL)
                } else {
                    clearSubtitleStateForNewMedia()
                }
            case .serverItem(let item):
                guard item.resourceURL != nil else {
                    lastError = "This item has no playable resource URL."
                    diagnostics.recordControlFailure(
                        action: "Server item cast",
                        device: renderer,
                        error: WallCastError.badResponse(lastError ?? "No playable resource URL")
                    )
                    return false
                }
                nowCastingTitle = try await castingSession.castServerItem(item, to: renderer)
                if item.upnpClass.hasPrefix("object.item.videoItem") {
                    let q = SubtitleSearch.query(fromFilename: item.title)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !q.isEmpty {
                        subtitle.prepareSearch(query: q)
                    } else {
                        clearSubtitleStateForNewMedia()
                    }
                } else {
                    clearSubtitleStateForNewMedia()
                }
            case .remoteURL(let url):
                nowCastingTitle = try await castingSession.castRemoteURL(url, to: renderer)
                if entry.mediaKind == .video {
                    prepareSubtitleSearch(for: url)
                } else {
                    clearSubtitleStateForNewMedia()
                }
            }
            upNext.didCast(entry)
            recordRecentCast(entry)
            userStoppedPlayback = false
            rememberRenderer(renderer)
            scheduleSlideshowTick()
            if let key = positionKey(for: entry),
               let savedPos = positionMemory[key], savedPos > 30 {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1.5))
                    self?.seek(to: savedPos)
                }
            }
            return true
        } catch {
            lastError = error.localizedDescription
            diagnostics.recordControlFailure(action: entry.controlActionName, device: renderer, error: error)
            return false
        }
    }

    func rememberRenderer(_ renderer: DLNADevice) {
        selectedRenderer = renderer
        preferredRendererID = renderer.id
        saveRecoveryState()
    }

    /// Move an active cast from the current renderer to `renderer`, resuming at
    /// the same playback position. No-op if nothing is playing.
    func transferCast(to renderer: DLNADevice) {
        guard let entry = upNext.current, !nowCastingTitle.isEmpty else { return }
        savePosition(for: entry, position: playback.position)
        // Stop transport without clearing queue state (keep current entry)
        slideshowTask?.cancel()
        castingSession.stop()
        nowCastingTitle = ""
        playback = PlaybackState()
        // cast() will auto-seek via positionMemory after the new session starts
        Task { await cast(entry, to: renderer) }
    }

    // MARK: - Transport controls

    func play() {
        if let cc = activeChromecastSession { cc.sendPlay() }
        else { sessionTask { try await self.castingSession.play() } }
    }

    func pause() {
        if let cc = activeChromecastSession { cc.sendPause() }
        else { sessionTask { try await self.castingSession.pause() } }
    }

    func stop() {
        if let current = upNext.current { savePosition(for: current, position: playback.position) }
        userStoppedPlayback = true
        playbackRecovery = nil
        upNext.stopAll()
        slideshowTask?.cancel()
        castingSession.stop()
        activeChromecastSession?.disconnect()
        activeChromecastSession = nil
        activeChromecastDevice = nil
        #if !MAS_BUILD
        activeAirPlaySession?.disconnect()
        activeAirPlaySession = nil
        activeAirPlayDevice = nil
        #endif
        stopScreenCast()
        nowCastingTitle = ""
        playback = PlaybackState()
        nowPlayingManager?.update(title: "", isPlaying: false, position: 0, duration: 0)
    }

    func skipToNext() {
        guard !isAdvancingQueue,
              activeScreenCastSession == nil else { return }
        #if !MAS_BUILD
        guard activeAirPlaySession == nil else { return }
        #endif
        slideshowTask?.cancel()
        if activeChromecastSession == nil {
            castingSession.stop()
        } else if upNext.queue.entries.isEmpty {
            // Nothing next on the Chromecast — end the session instead of
            // leaving the current item playing after a "skip".
            disconnectChromecast()
        }
        nowCastingTitle = ""
        playback = PlaybackState()
        Task { await advanceQueueIfNeeded() }
    }

    func skipToPrevious() {
        seek(to: 0)
    }

    func setSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        guard minutes > 0 else {
            sleepTimerEndDate = nil
            return
        }
        sleepTimerEndDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        sleepTimerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            self?.pause()
            self?.sleepTimerEndDate = nil
            self?.sleepTimerTask = nil
            self?.notifySleepTimerFired()
        }
    }

    func seek(to seconds: TimeInterval) {
        if let cc = activeChromecastSession { cc.sendSeek(to: seconds) }
        else { sessionTask { try await self.castingSession.seek(to: seconds) } }
    }

    func setVolume(_ volume: Int) {
        if let cc = activeChromecastSession { cc.sendSetVolume(Double(volume) / 100.0) }
        else { sessionTask { try await self.castingSession.setVolume(volume) } }
    }
    func toggleMute() {
        let target = !playback.muted
        sessionTask { try await self.castingSession.setMute(target) }
    }

    func startPolling(renderer: DLNADevice) { castingSession.startPolling(renderer: renderer) }

    func stopPolling() {
        castingSession.stopPolling()
    }

    @discardableResult
    func resumePlayback() async -> Bool {
        guard let recovery = playbackRecovery else { return false }
        do {
            nowCastingTitle = try await castingSession.resumeCurrentCast(at: recovery.resumePosition)
            userStoppedPlayback = false
            playbackRecovery = nil
            lastError = nil
            return true
        } catch {
            lastError = error.localizedDescription
            if let renderer = selectedRenderer ?? castingSession.renderer {
                diagnostics.recordControlFailure(action: "Playback reconnect", device: renderer, error: error)
            } else {
                diagnostics.recordFailure(title: "Playback reconnect failed", detail: error.localizedDescription)
            }
            return false
        }
    }

    func recordServerBrowseFailure(server: DLNADevice, objectID: String, error: Error) {
        diagnostics.recordServerBrowseFailure(server: server, objectID: objectID, error: error)
    }

    // MARK: - Subtitles

    func updateOpenSubtitlesSettings(_ settings: OpenSubtitlesSettings, password: String? = nil) {
        let previousUsername = openSubtitlesSettings.username.trimmingCharacters(in: .whitespacesAndNewlines)
        var normalized = settings
        normalized.languages = settings.normalizedLanguages.isEmpty ? "en" : settings.normalizedLanguages
        let currentUsername = normalized.username.trimmingCharacters(in: .whitespacesAndNewlines)
        openSubtitlesSettings = normalized
        openSubtitlesSettingsStore.save(normalized)
        openSubtitlesClient.invalidateSession()
        subtitle.clearAccountFeedback()
        if let password {
            if previousUsername != currentUsername {
                deleteOpenSubtitlesPassword(username: previousUsername)
            }
            openSubtitlesPassword = password
            saveOpenSubtitlesPassword(password, username: currentUsername)
        } else if previousUsername != currentUsername {
            openSubtitlesPassword = openSubtitlesCredentialStore.loadPassword(for: currentUsername)
        }
    }

    func searchOpenSubtitles(for fileURL: URL) async {
        await searchOpenSubtitles(query: SubtitleSearch.query(for: fileURL))
    }

    func searchOpenSubtitles(query: String) async {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        subtitleSearchQuery = trimmedQuery
        subtitleResults = []
        subtitleSearchError = nil
        subtitleSearchHasRun = true
        guard !trimmedQuery.isEmpty else {
            subtitleSearchError = OpenSubtitlesError.emptyQuery.localizedDescription
            return
        }
        guard openSubtitlesSettings.hasAPIKey else {
            subtitleSearchError = OpenSubtitlesError.missingAPIKey.localizedDescription
            return
        }

        isSearchingSubtitles = true
        defer { isSearchingSubtitles = false }
        do {
            subtitleResults = try await openSubtitlesClient.search(
                query: trimmedQuery,
                settings: openSubtitlesSettings
            )
        } catch {
            subtitleSearchError = error.localizedDescription
        }
    }

    func loadLocalSubtitle(_ fileURL: URL) async {
        isLoadingSubtitle = true
        loadingSubtitleID = "local"
        subtitleLoadError = nil
        defer {
            isLoadingSubtitle = false
            loadingSubtitleID = nil
        }
        do {
            loadedSubtitleName = try await castingSession.applySubtitleFile(fileURL)
            loadedSubtitleFileURL = fileURL
        } catch {
            subtitleLoadError = error.localizedDescription
        }
    }

    func downloadAndLoadSubtitle(_ subtitle: OpenSubtitlesSubtitle) async {
        isLoadingSubtitle = true
        loadingSubtitleID = subtitle.id
        subtitleLoadError = nil
        defer {
            isLoadingSubtitle = false
            loadingSubtitleID = nil
        }

        do {
            let credentials = OpenSubtitlesCredentials(
                username: openSubtitlesSettings.username,
                password: openSubtitlesPassword
            )
            let downloaded = try await openSubtitlesClient.downloadAuthenticated(
                subtitle,
                credentials: credentials,
                settings: openSubtitlesSettings
            )
            let fileURL = try writeSubtitleToTemporaryFile(downloaded)
            lastDownloadedSubtitle = downloaded
            loadedSubtitleName = try await castingSession.applySubtitleFile(fileURL)
            loadedSubtitleFileURL = fileURL
            if let remaining = downloaded.remainingDownloads {
                openSubtitlesQuotaMessage = "\(remaining) downloads left"
            } else {
                openSubtitlesQuotaMessage = downloaded.message
            }
        } catch {
            subtitleLoadError = error.localizedDescription
        }
    }

    deinit {
        discoverer.stop()
        discoveryTask?.cancel()
        slideshowTask?.cancel()
    }

    nonisolated static func upnpClass(forMime mime: String) -> String {
        MediaResourceDescriptor.upnpClass(forMime: mime)
    }

    private func sessionTask(_ operation: @escaping () async throws -> Void) {
        guard castingSession.renderer != nil else { return }
        Task {
            do {
                try await operation()
            } catch {
                self.lastError = error.localizedDescription
                if let renderer = self.selectedRenderer {
                    self.diagnostics.recordControlFailure(action: "Transport control", device: renderer, error: error)
                }
            }
        }
    }

    private func notifySleepTimerFired() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "Sleep timer"
            content.body = "WallCast has paused playback."
            let request = UNNotificationRequest(
                identifier: "wallcast.sleepTimer",
                content: content,
                trigger: nil
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    private func notifyQueueFinished() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "Queue finished"
            content.body = "All items in Up Next have been cast."
            let request = UNNotificationRequest(
                identifier: "wallcast.queueFinished",
                content: content,
                trigger: nil
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    private func notifyNowPlaying(_ title: String) {
        guard !title.isEmpty else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let center = UNUserNotificationCenter.current()
            center.removeDeliveredNotifications(withIdentifiers: ["wallcast.nowplaying"])
            let content = UNMutableNotificationContent()
            content.title = "Now Playing"
            content.body = title
            let request = UNNotificationRequest(
                identifier: "wallcast.nowplaying",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private func notifyJamEnqueue(url: URL) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let center = UNUserNotificationCenter.current()
            let content = UNMutableNotificationContent()
            content.title = "Jam — new link added"
            content.body = url.host.map { "From \($0)" } ?? url.absoluteString
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "wallcast.jam.\(url.absoluteString.hashValue)",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    // MARK: - Bookmark helpers (sandboxed security-scoped access for local files)

    private func storeBookmark(for url: URL, entryID: UUID) {
        guard let data = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        localFileBookmarks[entryID] = data
    }

    /// Resolves a bookmark to a URL and starts security-scoped access. Returns nil if resolution fails.
    private func resolveBookmark(_ data: Data, for entryID: UUID) -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            localFileBookmarks.removeValue(forKey: entryID)
            return nil
        }
        if isStale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            localFileBookmarks[entryID] = fresh
        }
        if url.startAccessingSecurityScopedResource() {
            activeBookmarkURLs[entryID] = url
        }
        return url
    }

    private func stopBookmarkAccess(for entryID: UUID) {
        if let url = activeBookmarkURLs.removeValue(forKey: entryID) {
            url.stopAccessingSecurityScopedResource()
        }
        localFileBookmarks.removeValue(forKey: entryID)
    }

    private func saveRecoveryState() {
        let bookmarkedIDs = Set(localFileBookmarks.keys)
        let snapshot = upNext.queueSnapshot(bookmarkedEntries: bookmarkedIDs)
        let bookmarkStrings = Dictionary(
            uniqueKeysWithValues: localFileBookmarks.map { ($0.key.uuidString, $0.value) }
        )
        persistence.save(
            WallCastSavedState(
                manualDevices: devices.filter(\.manuallyAdded),
                preferredRendererID: preferredRendererID,
                upNext: snapshot.queue.entries.isEmpty ? nil : snapshot,
                recentlyCast: recentlyCast,
                positionMemory: positionMemory,
                savedPlaylists: savedPlaylists,
                deviceAliases: deviceAliases,
                pinnedDeviceIDs: pinnedDeviceIDs,
                localFileBookmarks: bookmarkStrings
            )
        )
    }

    private func positionKey(for entry: PlaybackQueueEntry) -> String? {
        switch entry.source {
        case .localFile(let url): return url.absoluteString
        case .serverItem(let item): return item.resourceURL?.absoluteString
        case .remoteURL(let url): return url.absoluteString
        }
    }

    private func savePosition(for entry: PlaybackQueueEntry, position: TimeInterval) {
        guard position > 30, let key = positionKey(for: entry) else { return }
        positionMemory[key] = position
        saveRecoveryState()
    }

    private func clearPosition(for entry: PlaybackQueueEntry) {
        guard let key = positionKey(for: entry) else { return }
        positionMemory.removeValue(forKey: key)
    }

    func savedPosition(for entry: PlaybackQueueEntry) -> TimeInterval? {
        guard let key = positionKey(for: entry), let pos = positionMemory[key], pos > 30 else { return nil }
        return pos
    }

    func clearRecentlyCast() {
        recentlyCast.removeAll()
        saveRecoveryState()
    }

    func removeFromRecentlyCast(_ id: PlaybackQueueEntry.ID) {
        recentlyCast.removeAll { $0.id == id }
        saveRecoveryState()
    }

    private func recordRecentCast(_ entry: PlaybackQueueEntry) {
        guard case .localFile = entry.source else {
            // Deduplicate by id, keep newest at front.
            recentlyCast.removeAll { $0.id == entry.id }
            recentlyCast.insert(entry, at: 0)
            if recentlyCast.count > 10 { recentlyCast.removeLast() }
            return
        }
        // Local files are excluded — security scopes don't survive relaunch.
    }

    private func prepareSubtitleSearch(for fileURL: URL) {
        subtitle.prepareSearch(
            query: SubtitleSearch.query(for: fileURL)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func clearSubtitleStateForNewMedia() {
        subtitle.clearForNewMedia()
        subtitleOffset = 0
        lastDownloadedSubtitle = nil
        loadedSubtitleFileURL = nil
    }

    func reapplySubtitleWithCurrentOffset() {
        guard let downloaded = lastDownloadedSubtitle else { return }
        sessionTask {
            let fileURL = try self.writeSubtitleToTemporaryFile(downloaded)
            let name = try await self.castingSession.applySubtitleFile(fileURL)
            self.loadedSubtitleName = name
        }
    }

    private func saveOpenSubtitlesPassword(_ password: String, username: String) {
        do {
            if password.isEmpty {
                try openSubtitlesCredentialStore.deletePassword(for: username)
            } else {
                try openSubtitlesCredentialStore.savePassword(password, for: username)
            }
        } catch {
            subtitleLoadError = error.localizedDescription
            diagnostics.recordFailure(title: "OpenSubtitles password save failed", detail: error.localizedDescription)
        }
    }

    private func deleteOpenSubtitlesPassword(username: String) {
        do {
            try openSubtitlesCredentialStore.deletePassword(for: username)
        } catch {
            subtitleLoadError = error.localizedDescription
            diagnostics.recordFailure(title: "OpenSubtitles password delete failed", detail: error.localizedDescription)
        }
    }

    private func handlePlaybackUpdate(_ state: PlaybackState) {
        let previous = playback
        playback = state
        if state.transportState != "STOPPED" {
            if playbackRecovery != nil {
                lastError = nil
            }
            playbackRecovery = nil
        }
        nowPlayingManager?.update(
            title: nowCastingTitle,
            isPlaying: state.isPlaying,
            position: state.position,
            duration: state.duration
        )
        guard shouldAdvanceQueue(from: previous, to: state) else { return }
        Task { await advanceQueueIfNeeded() }
    }

    private func handlePlaybackFailure(_ error: Error) {
        guard !userStoppedPlayback,
              !nowCastingTitle.isEmpty,
              let renderer = selectedRenderer ?? castingSession.renderer else {
            return
        }
        playbackRecovery = PlaybackRecovery(
            rendererID: renderer.id,
            rendererName: renderer.friendlyName,
            resumePosition: playback.position
        )
        lastError = "Connection to \(renderer.friendlyName) was interrupted."
        diagnostics.recordFailure(
            title: "Playback connection interrupted",
            detail: "\(renderer.friendlyName): \(error.localizedDescription)"
        )
    }

    private func shouldAdvanceQueue(from previous: PlaybackState, to current: PlaybackState) -> Bool {
        guard !userStoppedPlayback,
              !isAdvancingQueue,
              !nowCastingTitle.isEmpty,
              current.transportState == "STOPPED" else {
            return false
        }
        return previous.transportState != "STOPPED"
    }

    private func advanceQueueIfNeeded() async {
        // An active Chromecast session owns the queue; otherwise DLNA.
        let chromecast = activeChromecastSession != nil ? activeChromecastDevice : nil
        let renderer = chromecast == nil ? (selectedRenderer ?? castingSession.renderer) : nil
        guard renderer != nil || chromecast != nil else { return }
        isAdvancingQueue = true
        defer { isAdvancingQueue = false }

        func castNext(_ entry: PlaybackQueueEntry) async {
            if let renderer {
                _ = await cast(entry, to: renderer)
            } else if let chromecast {
                await castViaChromecast(entry, to: chromecast)
            }
        }

        if upNext.repeatOneEnabled, let current = upNext.current {
            await castNext(current)
            notifyNowPlaying(nowCastingTitle)
            return
        }

        if let finished = upNext.current { clearPosition(for: finished) }

        guard let next = upNext.advanceAfterStop() else {
            castingSession.cleanup()
            nowCastingTitle = ""
            upNext.clearCurrent()
            notifyQueueFinished()
            return
        }
        await castNext(next)
        notifyNowPlaying(nowCastingTitle)
    }

    private func scheduleSlideshowTick() {
        slideshowTask?.cancel()
        guard SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: upNext.slideshowIsEnabled,
            currentIsImage: upNext.currentIsImage,
            isCasting: !nowCastingTitle.isEmpty
        ) else { return }

        let interval = upNext.slideshowInterval
        slideshowTask = Task { [weak self] in
            await self?.slideshowSleeper.sleep(for: interval)
            guard !Task.isCancelled else { return }
            await self?.advancePhotoSlideshowIfNeeded()
        }
    }

    private func advancePhotoSlideshowIfNeeded() async {
        guard upNext.slideshowIsEnabled,
              upNext.currentIsImage,
              !isAdvancingQueue,
              let renderer = selectedRenderer ?? castingSession.renderer else {
            return
        }

        isAdvancingQueue = true
        defer { isAdvancingQueue = false }

        let previousEntry = upNext.current
        guard let next = upNext.advanceSlideshow() else {
            upNext.stopSlideshow()
            scheduleSlideshowTick()
            return
        }
        let succeeded = await cast(next, to: renderer)
        if succeeded {
            upNext.resyncDeck()
        } else if let previousEntry {
            upNext.revertSlideshow(to: previousEntry)
        }
    }

    private func movePhotoSlideshow(_ direction: UpNext.PhotoDirection) async {
        guard isShowingPhoto,
              !isAdvancingQueue,
              let renderer = selectedRenderer ?? castingSession.renderer else {
            return
        }

        isAdvancingQueue = true
        defer { isAdvancingQueue = false }

        let previousEntry = upNext.current
        guard let next = upNext.movePhoto(direction) else { return }
        let succeeded = await cast(next, to: renderer)
        if succeeded {
            upNext.resyncDeck()
        } else if let previousEntry {
            upNext.revertSlideshow(to: previousEntry)
        }
    }

    private func writeSubtitleToTemporaryFile(_ subtitle: DownloadedSubtitle) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WallCastSubtitles", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeName = subtitle.fileName
            .components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>"))
            .joined(separator: "-")
        let fileName = safeName.lowercased().hasSuffix(".srt") ? safeName : "\(safeName).srt"
        let url = directory.appendingPathComponent(fileName)
        let data = subtitleOffset != 0 ? (SRTShift.shift(subtitle.data, by: subtitleOffset) ?? subtitle.data) : subtitle.data
        try data.write(to: url, options: .atomic)
        return url
    }
}

private extension PlaybackQueueEntry {
    var controlActionName: String {
        switch source {
        case .localFile: return "Local file cast"
        case .serverItem: return "Server item cast"
        case .remoteURL: return "Remote link cast"
        }
    }
}
