//  ChromecastSession.swift
//  WallCast
//  MIT License
//
//  CASTV2 session for a single Chromecast device.
//  Flow: TLS:8009 → CONNECT → LAUNCH CC1AD845 → LOAD.
//  Uses NWEndpoint.service so Network.framework resolves mDNS automatically.
//
//  BLOCKER GATE: the state machine is complete and unit-testable in isolation;
//  end-to-end verification requires a real Chromecast device.

import CryptoKit
import Foundation
import Network

// MARK: - Session

/// CASTV2 session for one Chromecast device. All public methods are @MainActor.
/// NWConnection I/O runs on an internal queue; state callbacks fire on MainActor.
@MainActor
final class ChromecastSession {

    enum State: Equatable {
        case idle
        case connecting
        case launching
        case ready
        case playing
        case paused
        case stopped
        case failed(String)
    }

    let device: ChromecastDevice

    /// Called on MainActor whenever the session state changes.
    var onStateChanged: ((State) -> Void)?
    /// Called on MainActor with the current playback position (seconds).
    var onPosition: ((TimeInterval) -> Void)?
    /// Called on MainActor when media reaches its natural end (IDLE with
    /// idleReason FINISHED) — the signal to advance the Up Next queue.
    /// Not fired for stops, load interruptions, or errors.
    var onFinished: (() -> Void)?

    private(set) var state: State = .idle

    // MARK: - Private state

    private let queue = DispatchQueue(label: "wallcast.chromecast.session")
    nonisolated private let reader = LockedCastFrameReader()
    private var conn: NWConnection?

    private var requestId = 1
    private var sessionId: String?
    private var transportId: String?
    private var mediaSessionId: Int?

    // Continuations (all MainActor-isolated; resumed via Task { @MainActor in ... })
    private var connectCont: CheckedContinuation<Void, Error>?
    private var launchCont: CheckedContinuation<String, Error>?
    private var loadCont: CheckedContinuation<Void, Error>?

    private var heartbeatTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    private let senderID = "sender-0"

    // MARK: - Init

    init(device: ChromecastDevice) {
        self.device = device
    }

    // MARK: - Public API

    /// Open a TLS connection to the Chromecast, send CONNECT, then LAUNCH the
    /// Default Media Receiver (CC1AD845). Returns the sessionId on success.
    func connect() async throws -> String {
        setState(.connecting)

        // TOFU (Trust On First Use): accept the Chromecast's self-signed cert on first connect,
        // then pin its SHA-256 fingerprint so rogue mDNS responders can't MITM later sessions.
        let deviceKey = device.serviceName
        let tlsOpts = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(
            tlsOpts.securityProtocolOptions,
            { _, trust, complete in
                let secTrust = sec_trust_copy_ref(trust).takeRetainedValue()
                guard let chain = SecTrustCopyCertificateChain(secTrust) as? [SecCertificate],
                      let leaf = chain.first else { complete(false); return }
                let certData = SecCertificateCopyData(leaf) as Data
                let fingerprint = Data(SHA256.hash(data: certData))
                complete(ChromecastCertStore.verify(fingerprint: fingerprint, forDevice: deviceKey))
            },
            .global()
        )
        let params = NWParameters(tls: tlsOpts)

        let endpoint = NWEndpoint.service(
            name: device.serviceName,
            type: "_googlecast._tcp",
            domain: "local.",
            interface: nil
        )
        let connection = NWConnection(to: endpoint, using: params)
        conn = connection

        // Phase 1: wait for TLS to become ready.
        try await withCheckedThrowingContinuation { [weak self] (cont: CheckedContinuation<Void, Error>) in
            guard let self else { cont.resume(throwing: ChromecastError.notConnected); return }
            connectCont = cont
            connection.stateUpdateHandler = { [weak self] nwState in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch nwState {
                    case .ready:
                        let c = connectCont; connectCont = nil; c?.resume()
                    case .failed(let err):
                        let c = connectCont; connectCont = nil; c?.resume(throwing: err)
                    case .cancelled:
                        let c = connectCont; connectCont = nil; c?.resume(throwing: CancellationError())
                    default: break
                    }
                }
            }
            connection.start(queue: queue)
        }

        startReceiving()
        startHeartbeat()

        // Send CONNECT to receiver-0 (no reply expected).
        send(frame(to: "receiver-0", ns: .connection, payload: #"{"type":"CONNECT","userAgent":"WallCast/1.0"}"#))

        // Phase 2: LAUNCH and wait for RECEIVER_STATUS.
        setState(.launching)
        return try await withCheckedThrowingContinuation { [weak self] cont in
            guard let self else { cont.resume(throwing: ChromecastError.notConnected); return }
            launchCont = cont
            let rid = nextID()
            send(frame(to: "receiver-0", ns: .receiver,
                       payload: #"{"type":"LAUNCH","requestId":\#(rid),"appId":"CC1AD845"}"#))
        }
    }

    /// Send LOAD to the established transport. Must call connect() first.
    /// Pass `subtitleURL` (a served WebVTT URL) to include a text track in the LOAD request.
    func load(url: URL, contentType: String, title: String, subtitleURL: URL? = nil) async throws {
        guard let tid = transportId, let sid = sessionId else { throw ChromecastError.notConnected }
        try await withCheckedThrowingContinuation { [weak self] (cont: CheckedContinuation<Void, Error>) in
            guard let self else { cont.resume(throwing: ChromecastError.notConnected); return }
            loadCont = cont
            let rid = nextID()
            let escapedURL   = url.absoluteString.jsonEscaped
            let escapedTitle = title.jsonEscaped

            let mediaExtra: String
            if let subURL = subtitleURL {
                let escapedSub = subURL.absoluteString.jsonEscaped
                let style = "{\"backgroundColor\":\"#00000000\",\"foregroundColor\":\"#FFFFFFFF\",\"fontScale\":1.0,\"windowType\":\"NONE\"}"
                let track = "{\"trackId\":1,\"type\":\"TEXT\",\"trackContentId\":\"\(escapedSub)\",\"trackContentType\":\"text/vtt\",\"name\":\"Subtitles\",\"language\":\"en\",\"subtype\":\"SUBTITLES\"}"
                mediaExtra = ",\"textTrackStyle\":\(style),\"tracks\":[\(track)],\"activeTrackIds\":[1]"
            } else {
                mediaExtra = ""
            }

            let payload = #"{"type":"LOAD","requestId":\#(rid),"sessionId":"\#(sid)","media":{"contentId":"\#(escapedURL)","contentType":"\#(contentType)","streamType":"BUFFERED","metadata":{"metadataType":0,"title":"\#(escapedTitle)"}\#(mediaExtra)},"autoplay":true,"currentTime":0}"#
            send(frame(to: tid, ns: .media, payload: payload))
        }
        startPositionPoll()
    }

    func sendPlay() {
        guard let tid = transportId, let msid = mediaSessionId else { return }
        send(frame(to: tid, ns: .media,
                   payload: #"{"type":"PLAY","mediaSessionId":\#(msid),"requestId":\#(nextID())}"#))
    }

    func sendPause() {
        guard let tid = transportId, let msid = mediaSessionId else { return }
        send(frame(to: tid, ns: .media,
                   payload: #"{"type":"PAUSE","mediaSessionId":\#(msid),"requestId":\#(nextID())}"#))
    }

    func sendSeek(to seconds: TimeInterval) {
        guard let tid = transportId, let msid = mediaSessionId else { return }
        send(frame(to: tid, ns: .media,
                   payload: #"{"type":"SEEK","currentTime":\#(seconds),"mediaSessionId":\#(msid),"requestId":\#(nextID())}"#))
    }

    /// Set receiver volume. `level` is 0.0–1.0.
    func sendSetVolume(_ level: Double) {
        let clamped = max(0.0, min(1.0, level))
        send(frame(to: "receiver-0", ns: .receiver,
                   payload: #"{"type":"SET_VOLUME","requestId":\#(nextID()),"volume":{"level":\#(clamped),"muted":false}}"#))
    }

    func disconnect() {
        heartbeatTask?.cancel()
        pollTask?.cancel()
        if let tid = transportId, let msid = mediaSessionId {
            send(frame(to: tid, ns: .media,
                       payload: #"{"type":"STOP","mediaSessionId":\#(msid),"requestId":\#(nextID())}"#))
        }
        conn?.cancel()
        conn = nil
        sessionId = nil; transportId = nil; mediaSessionId = nil
        setState(.stopped)
    }

    // MARK: - Internal helpers

    private func frame(to dest: String, ns: CastNamespace, payload: String) -> CastMessage {
        CastMessage(sourceId: senderID, destinationId: dest, namespace: ns.rawValue, payload: payload)
    }

    private func send(_ message: CastMessage) {
        conn?.send(content: message.framed(), completion: .contentProcessed { _ in })
    }

    private func nextID() -> Int {
        let id = requestId; requestId += 1; return id
    }

    private func setState(_ s: State) {
        state = s; onStateChanged?(s)
    }

    // MARK: - Testing seam

    /// Sets session and transport IDs and transitions to .ready — mirrors what
    /// connect() does after a successful LAUNCH. Internal so unit tests can reach
    /// the message-handling logic without a real network connection.
    func forceReadyState(sessionId: String, transportId: String) {
        self.sessionId = sessionId
        self.transportId = transportId
        setState(.ready)
    }

    // MARK: - Receive loop

    private func startReceiving() { receiveNext() }

    private func receiveNext() {
        conn?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, complete, error in
            guard let self else { return }
            if let data {
                self.reader.append(data)
                while let body = self.reader.next() {
                    guard let message = CastMessage.parse(body) else { continue }
                    Task { @MainActor [weak self] in self?.handle(message) }
                }
            }
            if error == nil && !complete {
                Task { @MainActor [weak self] in self?.receiveNext() }
            } else {
                Task { @MainActor [weak self] in
                    guard let self, self.state != .stopped else { return }
                    self.setState(.failed("Connection closed"))
                    let lc = self.launchCont; self.launchCont = nil
                    lc?.resume(throwing: ChromecastError.connectionLost)
                    let ldc = self.loadCont; self.loadCont = nil
                    ldc?.resume(throwing: ChromecastError.connectionLost)
                }
            }
        }
    }

    // MARK: - Message handler (MainActor)

    func handle(_ message: CastMessage) {
        guard let json = try? JSONSerialization.jsonObject(with: Data(message.payload.utf8)) as? [String: Any],
              let type = json["type"] as? String else { return }

        switch (message.namespace, type) {

        case (CastNamespace.heartbeat.rawValue, "PING"):
            send(frame(to: "receiver-0", ns: .heartbeat, payload: #"{"type":"PONG"}"#))

        case (CastNamespace.receiver.rawValue, "RECEIVER_STATUS") where state == .launching:
            guard let status = json["status"] as? [String: Any],
                  let apps = status["applications"] as? [[String: Any]],
                  let app = apps.first,
                  let sid = app["sessionId"] as? String,
                  let tid = app["transportId"] as? String else { return }
            sessionId = sid
            transportId = tid
            setState(.ready)
            // Open the media transport namespace.
            send(frame(to: tid, ns: .connection, payload: #"{"type":"CONNECT","userAgent":"WallCast/1.0"}"#))
            let c = launchCont; launchCont = nil; c?.resume(returning: sid)

        case (CastNamespace.media.rawValue, "MEDIA_STATUS"):
            guard let statuses = json["status"] as? [[String: Any]],
                  let status = statuses.first else { return }
            let playerState = status["playerState"] as? String ?? ""
            let currentTime = status["currentTime"] as? TimeInterval ?? 0
            if let msid = status["mediaSessionId"] as? Int { mediaSessionId = msid }

            let idleReason = status["idleReason"] as? String
            if loadCont != nil {
                if playerState != "IDLE" {
                    let c = loadCont; loadCont = nil; c?.resume()
                } else if idleReason == "ERROR" {
                    // Receiver refused the media — surface the reason immediately
                    // instead of waiting for the connection to drop.
                    let c = loadCont; loadCont = nil
                    c?.resume(throwing: ChromecastError.loadFailed("MEDIA_STATUS idleReason ERROR"))
                }
            }
            switch playerState {
            case "PLAYING":   setState(.playing)
            case "PAUSED":    setState(.paused)
            case "BUFFERING": break  // transient; stay in .ready/.playing
            case "IDLE" where loadCont == nil:
                setState(.idle)
                if idleReason == "FINISHED" { onFinished?() }
            default: break
            }
            onPosition?(currentTime)

        case (CastNamespace.media.rawValue, "LOAD_FAILED"):
            let code = json["detailedErrorCode"] as? Int
            let reason = code.map { "error code \($0)" } ?? "unknown reason"
            setState(.failed("Load failed: \(reason)"))
            let c = loadCont; loadCont = nil
            c?.resume(throwing: ChromecastError.loadFailed(reason))

        case (CastNamespace.connection.rawValue, "CLOSE"):
            guard state != .stopped else { return }
            setState(.failed("Transport closed"))
            let c = loadCont; loadCont = nil
            c?.resume(throwing: ChromecastError.connectionLost)

        default: break
        }
    }

    // MARK: - Heartbeat

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard !Task.isCancelled else { break }
                self?.sendPing()
            }
        }
    }

    private func sendPing() {
        send(frame(to: "receiver-0", ns: .heartbeat, payload: #"{"type":"PING"}"#))
    }

    // MARK: - Position polling

    private func startPositionPoll() {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { break }
                self?.requestStatus()
            }
        }
    }

    private func requestStatus() {
        guard let tid = transportId, let msid = mediaSessionId else { return }
        send(frame(to: tid, ns: .media,
                   payload: #"{"type":"GET_STATUS","mediaSessionId":\#(msid),"requestId":\#(nextID())}"#))
    }
}

// MARK: - Namespaces

private enum CastNamespace: String {
    case connection = "urn:x-cast:com.google.cast.tp.connection"
    case heartbeat  = "urn:x-cast:com.google.cast.tp.heartbeat"
    case receiver   = "urn:x-cast:com.google.cast.receiver"
    case media      = "urn:x-cast:com.google.cast.media"
}

// MARK: - Errors

enum ChromecastError: Error, LocalizedError {
    case notConnected
    case connectionLost
    case loadFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConnected:         return "Not connected to Chromecast."
        case .connectionLost:       return "Chromecast connection was lost."
        case .loadFailed(let why):  return "Chromecast could not load media: \(why)."
        }
    }
}

// MARK: - Thread-safe frame reader

/// CastFrameReader wrapped with a serial queue so the NWConnection queue
/// and MainActor can hand off data without a data race.
// Serializes all access through its own queue, so it is safe to touch from the
// network callback thread while the session stays main-actor-isolated.
private final class LockedCastFrameReader: @unchecked Sendable {
    private var inner = CastFrameReader()
    private let q = DispatchQueue(label: "wallcast.chromecast.reader")

    func append(_ data: Data) { q.sync { inner.append(data) } }
    func next() -> Data? { q.sync { inner.next() } }
}

// MARK: - JSON string escaping

private extension String {
    /// Escapes special characters for embedding in a JSON string literal.
    var jsonEscaped: String {
        var s = ""
        for ch in self {
            switch ch {
            case "\"": s += "\\\""
            case "\\": s += "\\\\"
            case "\n": s += "\\n"
            case "\r": s += "\\r"
            case "\t": s += "\\t"
            default:   s += String(ch)
            }
        }
        return s
    }
}

// MARK: - TOFU certificate store

/// Pins Chromecast TLS certificates by SHA-256 fingerprint per device service name.
/// Called from the Network.framework TLS verify block (background queue, no actor).
/// Thread-safety: UserDefaults is thread-safe for get/set; the worst race is two simultaneous
/// first-connects that both write the same fingerprint, which is harmless.
private enum ChromecastCertStore {
    private static let keyPrefix = "wallcast.chromecast.cert."

    /// Returns true if the cert is trusted.
    /// First connect: stores the fingerprint and returns true (TOFU).
    /// Subsequent connects: returns true only if the fingerprint matches the stored value.
    static func verify(fingerprint: Data, forDevice deviceKey: String) -> Bool {
        let udKey = keyPrefix + deviceKey
        if let stored = UserDefaults.standard.data(forKey: udKey) {
            return stored == fingerprint
        }
        UserDefaults.standard.set(fingerprint, forKey: udKey)
        return true
    }

    /// Removes the pinned cert for a device (call when the user wants to re-trust after a reset).
    static func forget(deviceKey: String) {
        UserDefaults.standard.removeObject(forKey: keyPrefix + deviceKey)
    }
}
