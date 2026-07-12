// AirPlay 1 uses Apple's proprietary HTTP/7000 protocol (App Store guideline 4.5.6).
// Excluded from MAS builds via the MAS_BUILD Swift Active Compilation Condition.
#if !MAS_BUILD
//  AirPlaySession.swift
//  WallCast
//  MIT License
//
//  AirPlay 1 sender for video URL playback. Speaks the HTTP control protocol
//  on port 7000 (mDNS-resolved via Network.framework). Each command is a
//  short-lived TCP connection: connect → send request → read until EOF → close.
//
//  Supported endpoints:
//    POST /play       – start playing a URL
//    POST /rate       – pause (value=0) / resume (value=1)
//    POST /scrub      – seek to a position in seconds
//    POST /stop       – stop playback
//    GET  /playback-info – position poll (returns a plist)
//
//  AirPlay 2 authentication (SRP pairing, HomeKit) is intentionally out of scope;
//  devices that require pairing (newer HomePods) will respond 401, which surfaces
//  as AirPlayError.authenticationRequired.

import Foundation
import Network

// MARK: - State

/// Lifecycle of one AirPlay cast session.
enum AirPlayState: Equatable {
    case idle
    case playing
    case paused
    case stopped
    case failed(String)
}

// MARK: - Error

enum AirPlayError: Error, LocalizedError {
    case connectionFailed
    case badResponse
    case httpError(Int)
    case authenticationRequired  // 401 — device requires AirPlay 2 pairing

    var errorDescription: String? {
        switch self {
        case .connectionFailed:          return "Could not connect to the AirPlay device."
        case .badResponse:               return "Unexpected response from the AirPlay device."
        case .httpError(let code):       return "AirPlay device returned HTTP \(code)."
        case .authenticationRequired:    return "This AirPlay device requires pairing (AirPlay 2) — not yet supported."
        }
    }
}

// MARK: - Session

@MainActor
final class AirPlaySession {
    private(set) var state: AirPlayState = .idle { didSet { onStateChanged?(state) } }

    var onStateChanged: ((AirPlayState) -> Void)?
    var onPosition: ((TimeInterval) -> Void)?

    private let device: AirPlayDevice
    private let netQueue = DispatchQueue(label: "wallcast.airplay.session")
    private var positionTask: Task<Void, Never>?

    init(device: AirPlayDevice) {
        self.device = device
    }

    // MARK: - Public API

    /// POST /play — starts playback of a remote URL. Throws on HTTP 4xx/5xx.
    func play(url: URL, title: String) async throws {
        let body = "Content-Location: \(url.absoluteString)\r\nStart-Position: 0.000000\r\n"
        let (status, _) = try await oneShot("POST", "/play",
                                            body: Data(body.utf8),
                                            contentType: "text/parameters")
        if status == 401 { throw AirPlayError.authenticationRequired }
        guard (200..<300).contains(status) else { throw AirPlayError.httpError(status) }
        state = .playing
        startPositionPoll()
    }

    func pause() async {
        _ = try? await oneShot("POST", "/rate?value=0")
        state = .paused
    }

    func resume() async {
        _ = try? await oneShot("POST", "/rate?value=1")
        state = .playing
    }

    /// Seek to an absolute position in seconds.
    func seek(to seconds: TimeInterval) async {
        _ = try? await oneShot("POST", "/scrub?position=\(seconds)")
    }

    func stop() async {
        positionTask?.cancel()
        positionTask = nil
        _ = try? await oneShot("POST", "/stop")
        state = .stopped
    }

    func disconnect() {
        positionTask?.cancel()
        positionTask = nil
        state = .stopped
    }

    // MARK: - Position polling

    private func startPositionPoll() {
        positionTask?.cancel()
        positionTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                await self.pollPosition()
            }
        }
    }

    private func pollPosition() async {
        guard let (status, body) = try? await oneShot("GET", "/playback-info"),
              (200..<300).contains(status) else { return }
        guard let info = try? PropertyListSerialization.propertyList(from: body, format: nil) as? [String: Any] else { return }

        let position = info["position"] as? Double ?? 0
        let duration = info["duration"] as? Double ?? 0
        let rate     = info["rate"] as? Double ?? 0

        onPosition?(position)

        // Detect natural end: non-zero duration, position at/past end, rate 0
        if duration > 0, position >= duration - 0.5, rate == 0 {
            positionTask?.cancel()
            positionTask = nil
            state = .stopped
        } else if rate == 0, state == .playing {
            state = .paused
        } else if rate != 0, state == .paused {
            state = .playing
        }
    }

    // MARK: - HTTP one-shot

    /// Opens a fresh TCP connection to the AirPlay device, sends one HTTP request,
    /// reads the full response (Connection: close), then closes.
    private func oneShot(
        _ method: String,
        _ path: String,
        body: Data? = nil,
        contentType: String? = nil
    ) async throws -> (status: Int, body: Data) {
        try await withCheckedThrowingContinuation { [weak self] cont in
            guard let self else { cont.resume(throwing: AirPlayError.connectionFailed); return }

            let endpoint = NWEndpoint.service(
                name: device.serviceName,
                type: "_airplay._tcp",
                domain: "local.",
                interface: nil
            )
            let c = NWConnection(to: endpoint, using: .tcp)
            var buf = Data()
            var done = false

            func finish(_ result: Result<(status: Int, body: Data), Error>) {
                guard !done else { return }
                done = true
                c.cancel()
                cont.resume(with: result)
            }

            func receiveLoop() {
                c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isEOF, error in
                    if let d = data, !d.isEmpty { buf.append(d) }
                    if let error = error {
                        // NWError cancelled = we closed it — parse what we have
                        if case .posix(let code) = error as? NWError, code == .ECANCELED, !buf.isEmpty {
                            if let parsed = Self.parseHTTPResponse(buf) { finish(.success(parsed)) }
                            else { finish(.failure(AirPlayError.badResponse)) }
                        } else {
                            finish(.failure(error))
                        }
                        return
                    }
                    if isEOF {
                        if let parsed = Self.parseHTTPResponse(buf) { finish(.success(parsed)) }
                        else { finish(.failure(AirPlayError.badResponse)) }
                        return
                    }
                    receiveLoop()
                }
            }

            c.stateUpdateHandler = { nwState in
                switch nwState {
                case .ready:
                    var headerLines = "\(method) \(path) HTTP/1.1\r\n"
                    headerLines += "Host: airplay\r\n"
                    headerLines += "Connection: close\r\n"
                    headerLines += "User-Agent: WallCast/1.0\r\n"
                    if let ct = contentType { headerLines += "Content-Type: \(ct)\r\n" }
                    let bodyData = body ?? Data()
                    if !bodyData.isEmpty { headerLines += "Content-Length: \(bodyData.count)\r\n" }
                    headerLines += "\r\n"
                    var packet = Data(headerLines.utf8)
                    packet.append(bodyData)
                    c.send(content: packet, completion: .contentProcessed { _ in receiveLoop() })
                case .failed(let e):
                    finish(.failure(e))
                case .cancelled:
                    if !buf.isEmpty, let parsed = Self.parseHTTPResponse(buf) { finish(.success(parsed)) }
                    // else — already finished from receiveLoop
                default:
                    break
                }
            }
            c.start(queue: self.netQueue)
        }
    }

    // MARK: - HTTP response parser

    nonisolated private static func parseHTTPResponse(_ data: Data) -> (status: Int, body: Data)? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEnd = data.range(of: separator) else { return nil }
        let headerData = data[data.startIndex..<headerEnd.lowerBound]
        let bodyData   = data[headerEnd.upperBound...]

        guard let headerStr = String(data: headerData, encoding: .utf8),
              let statusLine = headerStr.components(separatedBy: "\r\n").first else { return nil }

        // "HTTP/1.1 200 OK" → 200
        let parts = statusLine.components(separatedBy: " ")
        guard parts.count >= 2, let code = Int(parts[1]) else { return nil }
        return (code, Data(bodyData))
    }
}
#endif // !MAS_BUILD
