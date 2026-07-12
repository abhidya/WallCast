//  CastingSession.swift
//  WallCast
//  MIT License

import Foundation

@MainActor
final class CastingSession: PlaybackSessioning {
    var onPlaybackUpdate: ((PlaybackState) -> Void)?
    var onPlaybackFailure: ((Error) -> Void)?

    private let fileServer: LocalFileServer
    private let makeTransportClient: (DLNADevice) -> any AVTransportControlling
    private var pollTask: Task<Void, Never>?
    private var securityScopedURLs: [URL] = []
    private var currentResource: MediaResourceDescriptor?
    private(set) var renderer: DLNADevice?
    private(set) var title = ""

    init(
        fileServer: LocalFileServer = LocalFileServer(),
        makeTransportClient: @escaping (DLNADevice) -> any AVTransportControlling = { AVTransportClient(device: $0) }
    ) {
        self.fileServer = fileServer
        self.makeTransportClient = makeTransportClient
    }

    func castLocalFile(_ fileURL: URL, to renderer: DLNADevice) async throws -> String {
        releaseSecurityScopes()
        startSecurityScope(for: fileURL)

        try fileServer.start()
        let servedURL = try fileServer.register(fileURL: fileURL)
        let resource = MediaResourceDescriptor(localFile: fileURL, servedURL: servedURL)
        try await set(resource: resource, on: renderer)
        return resource.title
    }

    func castServerItem(_ item: MediaItem, to renderer: DLNADevice) async throws -> String {
        let resource = try MediaResourceDescriptor(serverItem: item)
        try await set(resource: resource, on: renderer)
        return resource.title
    }

    func castRemoteURL(_ url: URL, to renderer: DLNADevice) async throws -> String {
        let resource = MediaResourceDescriptor(remoteURL: url)
        try await set(resource: resource, on: renderer)
        return resource.title
    }

    func applySubtitleFile(_ fileURL: URL) async throws -> String {
        guard let renderer else { throw WallCastError.noAVTransport }
        guard var resource = currentResource else {
            throw WallCastError.badResponse("Cast a video before loading subtitles.")
        }

        startSecurityScope(for: fileURL)
        try fileServer.start()
        let servedURL = try fileServer.register(fileURL: fileURL)
        resource.subtitle = MediaResourceDescriptor.Subtitle(localFile: fileURL, servedURL: servedURL)
        let resumeAt = (try? await client().playbackState().position) ?? 0

        try await set(resource: resource, on: renderer)
        if resumeAt > 3 {
            try? await client().seek(to: resumeAt)
        }
        return resource.subtitle?.fileName ?? fileURL.lastPathComponent
    }

    func resumeCurrentCast(at position: TimeInterval) async throws -> String {
        guard let renderer else { throw WallCastError.noAVTransport }
        guard let resource = currentResource else {
            throw WallCastError.badResponse("No active cast to reconnect.")
        }
        try await set(resource: resource, on: renderer)
        if position > 3 {
            try? await client().seek(to: position)
        }
        return resource.title
    }

    func play() async throws {
        try await client().play()
    }

    func pause() async throws {
        try await client().pause()
    }

    func stop() {
        let stoppedRenderer = renderer
        cleanup()
        if let stoppedRenderer {
            let client = makeTransportClient(stoppedRenderer)
            Task {
                try? await client.stop()
            }
        }
    }

    func seek(to seconds: TimeInterval) async throws {
        try await client().seek(to: seconds)
    }

    func setVolume(_ volume: Int) async throws {
        try await client().setVolume(volume)
    }

    func setMute(_ muted: Bool) async throws {
        try await client().setMute(muted)
    }

    func startPolling(renderer: DLNADevice) {
        self.renderer = renderer
        stopPolling()
        let client = makeTransportClient(renderer)
        pollTask = Task { [weak self] in
            var consecutiveFailures = 0
            var didReportFailure = false
            while !Task.isCancelled {
                do {
                    let state = try await client.playbackState()
                    consecutiveFailures = 0
                    didReportFailure = false
                    await MainActor.run { self?.onPlaybackUpdate?(state) }
                } catch {
                    consecutiveFailures += 1
                    if consecutiveFailures >= 3, !didReportFailure {
                        didReportFailure = true
                        await MainActor.run { self?.onPlaybackFailure?(error) }
                    }
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func serveLocalFile(_ fileURL: URL) throws -> URL {
        try fileServer.start()
        startSecurityScope(for: fileURL)
        return try fileServer.register(fileURL: fileURL)
    }

    /// Serve in-memory WebVTT text for Chromecast subtitle delivery.
    func registerSubtitleWebVTT(_ text: String) throws -> URL {
        try fileServer.start()
        return try fileServer.registerText(text)
    }

    func setJam(code: String?, onEnqueue: ((URL) -> Void)?) {
        fileServer.setJam(code: code, onEnqueue: onEnqueue)
    }

    var jamJoinURL: URL? { fileServer.jamJoinURL }

    // MARK: - Screen cast stream passthrough

    var screenCastURL: URL? {
        guard fileServer.isRunning else { return nil }
        return fileServer.screenCastURL
    }

    func startScreenStream() throws {
        try fileServer.start()
        fileServer.startScreenStream()
    }

    func stopScreenStream() {
        fileServer.stopScreenStream()
    }

    func writeScreenPackets(_ data: Data) {
        fileServer.writeScreenPackets(data)
    }

    func cleanup() {
        stopPolling()
        title = ""
        renderer = nil
        currentResource = nil
        fileServer.stop()
        releaseSecurityScopes()
    }

    deinit {
        pollTask?.cancel()
        fileServer.stop()
        securityScopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
    }

    private func set(resource: MediaResourceDescriptor, on renderer: DLNADevice) async throws {
        let client = makeTransportClient(renderer)
        try await client.setMedia(resource)
        try await client.play()
        self.renderer = renderer
        currentResource = resource
        title = resource.title
        startPolling(renderer: renderer)
    }

    private func client() throws -> any AVTransportControlling {
        guard let renderer else { throw WallCastError.noAVTransport }
        return makeTransportClient(renderer)
    }

    private func startSecurityScope(for fileURL: URL) {
        guard fileURL.startAccessingSecurityScopedResource() else { return }
        securityScopedURLs.append(fileURL)
    }

    private func releaseSecurityScopes() {
        securityScopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        securityScopedURLs.removeAll()
    }
}
