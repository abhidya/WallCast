//  WallCastApp.swift
//  WallCast — free & open-source DLNA/UPnP caster for iOS and macOS.
//  No ads. No subscriptions. No tracking. MIT License.

import AppKit
import SwiftUI

@main
struct WallCastApp: App {
    @NSApplicationDelegateAdaptor(WallCastAppDelegate.self) var appDelegate
    @StateObject private var controller: CastController

    init() {
        let controller = Self.makeController()
        _controller = StateObject(wrappedValue: controller)
        // Wire up the intent bridge early so AppIntents and dock-drop events
        // can reach the controller before the window's onAppear fires.
        CastIntentBridge.shared.controller = controller
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            WallCastMainWindow(controller: controller)
        }
        .commands {
            WallCastCommands(controller: controller)
        }
        .defaultLaunchBehavior(.presented)

        Window("WallCast Review Demo", id: "review-demo") {
            ReviewDemoRootView()
        }
        .defaultSize(width: 980, height: 720)

        MenuBarExtra {
            MenuBarExtraView()
                .environmentObject(controller)
        } label: {
            Image(systemName: "rectangle.on.rectangle")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(controller)
        }
    }

    static func makeController(arguments: [String] = ProcessInfo.processInfo.arguments) -> CastController {
        if WallCastLaunchArguments.contains(WallCastLaunchArguments.emptyDiscovery, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.diagnosticsFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.subtitlesFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.discoveryErrorFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.controlErrorFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastNoRendererFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastSingleRendererFixture, in: arguments)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastTwoRendererFixture, in: arguments) {
            let openSubtitlesSettingsStore = FixtureOpenSubtitlesSettingsStore()
            let playbackSession = FixturePlaybackSession()
            let controller = CastController(
                openSubtitlesSettingsStore: openSubtitlesSettingsStore,
                openSubtitlesCredentialStore: FixtureOpenSubtitlesCredentialStore(passwords: [
                    "fixture-user": "fixture-password"
                ]),
                openSubtitlesClient: OpenSubtitlesClient(
                    userAgent: "WallCast UI Fixture v1.0",
                    httpClient: FixtureOpenSubtitlesHTTPClient()
                ),
                discoverer: NoopDeviceDiscoverer(),
                castingSession: playbackSession,
                discoverySettleDelayNanoseconds: 0,
                startsBonjourDiscovery: false
            )
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.diagnosticsFixture, in: arguments) {
                applyDiagnosticsFixture(to: controller)
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.subtitlesFixture, in: arguments) {
                applyOpenSubtitlesFixture(to: controller)
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.controlErrorFixture, in: arguments) {
                applyDiagnosticsFixture(to: controller)
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastSingleRendererFixture, in: arguments) {
                applyQuickCastFixture(to: controller, rendererCount: 1)
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastTwoRendererFixture, in: arguments) {
                applyQuickCastFixture(to: controller, rendererCount: 2)
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.discoveryErrorFixture, in: arguments) {
                controller.lastError = "Could not start network discovery: permission denied"
            }
            if WallCastLaunchArguments.contains(WallCastLaunchArguments.controlErrorFixture, in: arguments) {
                controller.lastError = "Device rejected the command: 701 Transition not available"
            }
            return controller
        }
        return CastController()
    }

    static func makeReviewDemoController() -> CastController {
        let controller = CastController(
            openSubtitlesSettingsStore: FixtureOpenSubtitlesSettingsStore(),
            openSubtitlesCredentialStore: FixtureOpenSubtitlesCredentialStore(passwords: [
                "fixture-user": "fixture-password"
            ]),
            openSubtitlesClient: OpenSubtitlesClient(
                userAgent: "WallCast Review Demo v1.0",
                httpClient: FixtureOpenSubtitlesHTTPClient()
            ),
            discoverer: NoopDeviceDiscoverer(),
            castingSession: FixturePlaybackSession(),
            discoverySettleDelayNanoseconds: 0,
            startsBonjourDiscovery: false
        )
        applyDiagnosticsFixture(to: controller)
        applyOpenSubtitlesFixture(to: controller)

        let demoRenderers = [
            reviewDemoDevice(
                id: "uuid:wallcast-review-demo-tv",
                name: "Review Demo TV (simulated)",
                port: 8008
            ),
            reviewDemoDevice(
                id: "uuid:wallcast-review-demo-projector",
                name: "Review Demo Projector (simulated)",
                port: 8010
            ),
        ]
        controller.devices = demoRenderers
        controller.selectedRenderer = demoRenderers[0]
        controller.preferredRendererID = demoRenderers[0].id
        controller.nowCastingTitle = "WallCast Review Sample"
        controller.playback = PlaybackState(
            transportState: "PLAYING",
            trackURI: ReviewDemoMode.sampleMediaURL.absoluteString,
            trackTitle: "WallCast Review Sample",
            position: 42,
            duration: 180,
            volume: 35,
            muted: false
        )
        controller.enqueueItems([
            PlaybackQueueEntry(
                remoteURL: ReviewDemoMode.sampleMediaURL,
                title: "Apple HLS Sample Stream"
            ),
            PlaybackQueueEntry(
                remoteURL: ReviewDemoMode.sampleMediaURL,
                title: "Review Queue Example"
            ),
        ])
        return controller
    }

    private static func reviewDemoDevice(id: String, name: String, port: Int) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: name,
            manufacturer: "WallCast Review Demo",
            modelName: "Simulated Renderer — no hardware playback claimed",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://127.0.0.1:\(port)/rootDesc.xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://127.0.0.1:\(port)/AVTransport/control")!
                )
            ]
        )
    }

    private static func applyDiagnosticsFixture(to controller: CastController) {
        let location = URL(string: "http://127.0.0.1:8008/rootDesc.xml")!
        let device = DLNADevice(
            id: "uuid:wallcast-ui-fixture-tv",
            friendlyName: "Living Room TV",
            manufacturer: "WallCast QA",
            modelName: "Renderer Fixture",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: location,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://127.0.0.1:8008/AVTransport/control")!
                )
            ]
        )
        let startedAt = Date(timeIntervalSince1970: 1_780_000_000)
        var diagnostics = DiagnosticsReport()
        diagnostics.startScan(
            searchTargets: [
                "urn:schemas-upnp-org:device:MediaRenderer:1",
                "urn:schemas-upnp-org:device:MediaServer:1",
                "ssdp:all"
            ],
            now: startedAt
        )
        diagnostics.recordLocation(location, now: startedAt.addingTimeInterval(1))
        diagnostics.recordDescriptionLoaded(location: location, device: device, now: startedAt.addingTimeInterval(2))
        diagnostics.recordControlFailure(
            action: "Stop",
            device: device,
            error: WallCastError.soapFault("701 Transition not available"),
            now: startedAt.addingTimeInterval(3)
        )
        diagnostics.finishScan(devices: [device], now: startedAt.addingTimeInterval(4))

        controller.devices = [device]
        controller.diagnostics = diagnostics
    }

    private static func applyQuickCastFixture(to controller: CastController, rendererCount: Int) {
        let renderers = [
            DLNADevice(
                id: "uuid:wallcast-ui-quick-cast-living-room",
                friendlyName: "Living Room TV",
                manufacturer: "WallCast QA",
                modelName: "Quick Cast Fixture",
                deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
                location: URL(string: "http://127.0.0.1:8008/rootDesc.xml")!,
                services: [
                    UPnPService(
                        serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                        controlURL: URL(string: "http://127.0.0.1:8008/AVTransport/control")!
                    )
                ]
            ),
            DLNADevice(
                id: "uuid:wallcast-ui-quick-cast-office",
                friendlyName: "Office Projector",
                manufacturer: "WallCast QA",
                modelName: "Quick Cast Fixture",
                deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
                location: URL(string: "http://127.0.0.1:8010/rootDesc.xml")!,
                services: [
                    UPnPService(
                        serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                        controlURL: URL(string: "http://127.0.0.1:8010/AVTransport/control")!
                    )
                ]
            )
        ]
        controller.devices = Array(renderers.prefix(rendererCount))
    }

    private static func applyOpenSubtitlesFixture(to controller: CastController) {
        let renderer = DLNADevice(
            id: "uuid:wallcast-ui-subtitle-tv",
            friendlyName: "Living Room TV",
            manufacturer: "WallCast QA",
            modelName: "Subtitle Fixture",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://127.0.0.1:8008/rootDesc.xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://127.0.0.1:8008/AVTransport/control")!
                )
            ]
        )
        controller.devices = [renderer]
        controller.selectedRenderer = renderer
        controller.preferredRendererID = renderer.id
        controller.nowCastingTitle = "The.Show.S02E03.mkv"
        controller.playback = PlaybackState(
            transportState: "PLAYING",
            trackURI: "http://127.0.0.1:9000/local/The.Show.S02E03.mkv",
            trackTitle: "The.Show.S02E03.mkv",
            position: 120,
            duration: 2_700,
            volume: 42,
            muted: false
        )
        controller.openSubtitlesSettings = OpenSubtitlesSettings(
            apiKey: "fixture-api-key",
            username: "fixture-user",
            languages: "en",
            autoSearchFilenames: true,
            includeHearingImpaired: true,
            includeMachineTranslated: false
        )
        controller.openSubtitlesPassword = "fixture-password"
        controller.subtitleSearchQuery = "The Show S02E03"
        controller.subtitleSearchHasRun = true
        controller.subtitleResults = SubtitleSearch.ranked([
            OpenSubtitlesSubtitle(
                subtitleID: "machine",
                language: "en",
                fileID: 456,
                fileName: "Different.Movie.machine.srt",
                release: "Different Movie Machine",
                downloadCount: 25_000,
                ratings: 9.6,
                points: 0,
                fromTrusted: false,
                hd: false,
                hearingImpaired: false,
                aiTranslated: false,
                machineTranslated: true,
                moviehashMatch: false,
                webpageURL: URL(string: "https://www.opensubtitles.com/subtitles/machine"),
                score: 0
            ),
            OpenSubtitlesSubtitle(
                subtitleID: "best",
                language: "en",
                fileID: 123,
                fileName: "The.Show.S02E03.WEB.srt",
                release: "The Show S02E03 WEB",
                downloadCount: 8_400,
                ratings: 8.7,
                points: 10,
                fromTrusted: true,
                hd: true,
                hearingImpaired: false,
                aiTranslated: false,
                machineTranslated: false,
                moviehashMatch: true,
                webpageURL: URL(string: "https://www.opensubtitles.com/subtitles/best"),
                score: 0
            )
        ], query: "The Show S02E03")
    }
}

enum ReviewDemoMode {
    static let sampleMediaURL = URL(
        string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"
    )!

    static func isRequest(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "wallcast" && url.host?.lowercased() == "demo"
    }
}

private struct WallCastMainWindow: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var controller: CastController
    @ObservedObject private var externalMediaOpenBridge = ExternalMediaOpenBridge.shared
    @State private var externallyOpenedFileURLs: [URL] = []
    @State private var showExternalRendererChooser = false

    var body: some View {
        ContentView()
            .environmentObject(controller)
            .onOpenURL { url in
                if ReviewDemoMode.isRequest(url) {
                    openWindow(id: "review-demo")
                } else {
                    controller.handleURLScheme(url)
                }
            }
            .onAppear {
                externalMediaOpenBridge.installMainWindowOpener {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                consumeExternalMediaOpenIfNeeded()
            }
            .onChange(of: externalMediaOpenBridge.pendingFileURLs) { _, _ in
                consumeExternalMediaOpenIfNeeded()
            }
            .sheet(isPresented: $showExternalRendererChooser) {
                RendererChooserView(
                    title: "Choose TV or projector",
                    selection: controller.rendererSelection,
                    isDiscovering: controller.isDiscovering,
                    onSelect: { renderer in
                        guard !externallyOpenedFileURLs.isEmpty else { return }
                        castExternallyOpenedFiles(externallyOpenedFileURLs, to: renderer)
                    },
                    onRefresh: { controller.refresh() },
                    onAddManually: { address in
                        Task { await controller.addManually(address: address) }
                    }
                )
            }
    }

    private func consumeExternalMediaOpenIfNeeded() {
        let fileURLs = externalMediaOpenBridge.consumePendingFileURLs()
        routeExternalMediaOpen(fileURLs)
    }

    private func routeExternalMediaOpen(_ fileURLs: [URL]) {
        guard !fileURLs.isEmpty else { return }
        externallyOpenedFileURLs = fileURLs
        if let renderer = controller.rendererSelection.automaticQuickCastRenderer {
            castExternallyOpenedFiles(fileURLs, to: renderer)
        } else {
            showExternalRendererChooser = true
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func castExternallyOpenedFiles(_ fileURLs: [URL], to renderer: DLNADevice) {
        showExternalRendererChooser = false
        Task {
            let succeeded = await controller.castLocalFiles(fileURLs, to: renderer)
            externallyOpenedFileURLs = []
            if succeeded {
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}

@MainActor
private final class ExternalMediaOpenBridge: ObservableObject {
    static let shared = ExternalMediaOpenBridge()

    @Published private(set) var pendingFileURLs: [URL] = []
    private var openMainWindow: (() -> Void)?

    private init() {}

    func installMainWindowOpener(_ opener: @escaping () -> Void) {
        openMainWindow = opener
    }

    func requestMainWindow() {
        openMainWindow?()
    }

    func post(_ fileURLs: [URL]) {
        pendingFileURLs = fileURLs
    }

    func consumePendingFileURLs() -> [URL] {
        let fileURLs = pendingFileURLs
        pendingFileURLs = []
        return fileURLs
    }
}

private struct ReviewDemoRootView: View {
    @StateObject private var controller = WallCastApp.makeReviewDemoController()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Review Demo — Simulated Devices")
                    .font(.headline)
                Text("This pre-populated window demonstrates WallCast’s interface. Demo devices do not claim real hardware playback; the separate review video shows the physical workflow.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Sample link: \(ReviewDemoMode.sampleMediaURL.absoluteString)")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.regularMaterial)

            ContentView()
                .environmentObject(controller)
        }
    }
}

final class WallCastAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--wallcast-ui-") }) else { return }
        // XCTest establishes its automation connection in the first ~1 s of launch.
        // Calling setActivationPolicy during that window causes "Timed out while
        // enabling automation mode". Delaying to 1.5 s lets automation finish, then
        // resets the .accessory policy (set by MenuBarExtra) to .regular — so XCTest's
        // poll loop can activate the window in < 2 s instead of waiting 60 s.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            NSApp.setActivationPolicy(.regular)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let controller = CastIntentBridge.shared.controller,
              !controller.nowCastingTitle.isEmpty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Quit while casting?"
        alert.informativeText = "WallCast is casting \"\(controller.nowCastingTitle)\". Quitting will stop playback."
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    // Handles files dropped on the dock icon and "Open With WallCast" from Finder.
    // Media files: cast first, enqueue rest (mirrors DeviceListView drop behaviour).
    // M3U/M3U8 playlists: import all channels to Up Next.
    func application(_ application: NSApplication, open urls: [URL]) {
        let fileURLs = urls.filter { $0.isFileURL }
        guard !fileURLs.isEmpty else { return }

        var mediaFiles: [URL] = []
        var playlistFiles: [URL] = []
        for url in fileURLs {
            let ext = url.pathExtension.lowercased()
            if ext == "m3u" || ext == "m3u8" { playlistFiles.append(url) }
            else { mediaFiles.append(url) }
        }

        if !mediaFiles.isEmpty {
            postExternalMediaOpen(mediaFiles)
        }
        guard let controller = CastIntentBridge.shared.controller else { return }
        for url in playlistFiles {
            Task {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
                let channels = M3UPlaylist.parse(text)
                controller.importPlaylist(channels)
            }
        }
    }

    private func postExternalMediaOpen(_ fileURLs: [URL]) {
        Task { @MainActor in
            ExternalMediaOpenBridge.shared.requestMainWindow()
            ExternalMediaOpenBridge.shared.post(fileURLs)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

private final class NoopDeviceDiscoverer: DeviceDiscovering {
    var onLocation: ((URL) -> Void)?
    let searchTargets: [String] = []

    func start() throws {}
    func stop() {}
}

private final class FixturePlaybackSession: PlaybackSessioning {
    var onPlaybackUpdate: ((PlaybackState) -> Void)?
    var onPlaybackFailure: ((Error) -> Void)?
    var renderer: DLNADevice?
    private var title = ""

    func castLocalFile(_ fileURL: URL, to renderer: DLNADevice) async throws -> String {
        self.renderer = renderer
        title = fileURL.lastPathComponent
        return title
    }

    func castServerItem(_ item: MediaItem, to renderer: DLNADevice) async throws -> String {
        self.renderer = renderer
        title = item.title
        return title
    }

    func castRemoteURL(_ url: URL, to renderer: DLNADevice) async throws -> String {
        self.renderer = renderer
        title = MediaResourceDescriptor.title(forRemoteURL: url)
        return title
    }

    func serveLocalFile(_ fileURL: URL) throws -> URL { fileURL }
    func registerSubtitleWebVTT(_ text: String) throws -> URL { URL(string: "http://127.0.0.1:8000/sub.vtt")! }

    func setJam(code: String?, onEnqueue: ((URL) -> Void)?) {}

    var jamJoinURL: URL? { nil }

    func applySubtitleFile(_ fileURL: URL) async throws -> String {
        fileURL.lastPathComponent
    }

    func resumeCurrentCast(at position: TimeInterval) async throws -> String {
        title
    }

    func play() async throws {}
    func pause() async throws {}
    func stop() { renderer = nil }
    func seek(to seconds: TimeInterval) async throws {}
    func setVolume(_ volume: Int) async throws {}
    func setMute(_ muted: Bool) async throws {}
    func startPolling(renderer: DLNADevice) { self.renderer = renderer }
    func stopPolling() {}
    func cleanup() {
        renderer = nil
        title = ""
    }
}

private final class FixtureOpenSubtitlesSettingsStore: OpenSubtitlesSettingsStore {
    private var settings = OpenSubtitlesSettings(
        apiKey: "fixture-api-key",
        username: "fixture-user",
        languages: "en"
    )

    func load() -> OpenSubtitlesSettings {
        settings
    }

    func save(_ settings: OpenSubtitlesSettings) {
        self.settings = settings
    }
}

private final class FixtureOpenSubtitlesCredentialStore: OpenSubtitlesCredentialStore {
    private var passwords: [String: String]

    init(passwords: [String: String] = [:]) {
        self.passwords = passwords
    }

    func loadPassword(for username: String) -> String {
        passwords[username] ?? ""
    }

    func savePassword(_ password: String, for username: String) throws {
        passwords[username] = password
    }

    func deletePassword(for username: String) throws {
        passwords.removeValue(forKey: username)
    }
}

private final class FixtureOpenSubtitlesHTTPClient: HTTPClient {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let data: Data
        switch request.url?.path {
        case "/api/v1/login":
            data = Data("""
            {
              "token": "fixture-token",
              "base_url": "api.opensubtitles.com",
              "user": { "allowed_downloads": 100, "remaining_downloads": 99 },
              "status": 200
            }
            """.utf8)
        case "/api/v1/subtitles":
            data = Data("""
            {
              "data": [
                {
                  "attributes": {
                    "subtitle_id": "best",
                    "language": "en",
                    "download_count": 8400,
                    "ratings": "8.7",
                    "points": 10,
                    "from_trusted": true,
                    "hd": true,
                    "hearing_impaired": false,
                    "ai_translated": false,
                    "machine_translated": false,
                    "moviehash_match": true,
                    "release": "The Show S02E03 WEB",
                    "url": "https://www.opensubtitles.com/subtitles/best",
                    "files": [
                      { "file_id": 123, "file_name": "The.Show.S02E03.WEB.srt" }
                    ]
                  }
                }
              ]
            }
            """.utf8)
        case "/api/v1/download":
            data = Data("""
            {
              "link": "http://127.0.0.1/subtitles/The.Show.S02E03.WEB.srt",
              "file_name": "The.Show.S02E03.WEB.srt",
              "remaining": 98,
              "message": "fixture quota ok"
            }
            """.utf8)
        default:
            data = Data("1\n00:00:01,000 --> 00:00:02,000\nHello from WallCast\n".utf8)
        }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }
}
