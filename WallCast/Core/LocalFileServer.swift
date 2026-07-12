//  LocalFileServer.swift
//  WallCast — tiny HTTP server that serves user-picked local files to a
//  renderer on the LAN. Supports GET/HEAD and byte-range requests (required
//  for seeking on most TVs).
//  MIT License

import Foundation
import Network

final class LocalFileServer {
    private let queue = DispatchQueue(label: "wallcast.httpserver")
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var files: [String: URL] = [:]          // token -> file URL
    private var textFiles: [String: Data] = [:]     // token -> in-memory UTF-8 content

    // Screen cast: live MPEG-TS stream connections (/screen endpoint)
    private var screenConnections: [ObjectIdentifier: NWConnection] = [:]
    private(set) var isServingScreen = false
    private var screenToken: String?

    private(set) var port: UInt16 = 0
    private var jamCode: String?
    private var jamRateLimiter = JamRateLimiter()
    private var onJamEnqueue: ((URL) -> Void)?

    var isRunning: Bool { listener != nil }

    /// The address a guest opens to join the jam (the GET form), or nil when the
    /// server isn't reachable on the LAN. Shown on the host so guests know where
    /// to send their code — the code alone is useless without it.
    var jamJoinURL: URL? {
        guard isRunning, port != 0, let ip = Self.primaryIPv4Address() else { return nil }
        return URL(string: "http://\(ip):\(port)/jam")
    }

    /// URL of the live MPEG-TS screen cast endpoint (with auth token), or nil when not running.
    var screenCastURL: URL? {
        guard isRunning, port != 0, let ip = Self.primaryIPv4Address(), let token = screenToken else { return nil }
        return URL(string: "http://\(ip):\(port)/screen?token=\(token)")
    }

    // MARK: - Screen cast stream

    /// Arms the /screen endpoint with a fresh single-use stream token.
    /// The token is embedded in screenCastURL and must be present on every /screen request.
    func startScreenStream() {
        let token = UUID().uuidString
        queue.async {
            self.screenToken = token
            self.isServingScreen = true
        }
    }

    /// Closes all active /screen connections and disarms the endpoint.
    func stopScreenStream() {
        queue.async {
            self.isServingScreen = false
            self.screenToken = nil
            for conn in self.screenConnections.values { conn.cancel() }
            self.screenConnections.removeAll()
        }
    }

    /// Broadcast MPEG-TS packets to every connected /screen client.
    func writeScreenPackets(_ data: Data) {
        guard !data.isEmpty else { return }
        // Chunked encoding: hex-length CRLF data CRLF
        let chunkHeader = String(data.count, radix: 16, uppercase: false) + "\r\n"
        var frame = Data(chunkHeader.utf8)
        frame.append(data)
        frame.append(contentsOf: "\r\n".utf8)
        queue.async {
            for (key, conn) in self.screenConnections {
                conn.send(content: frame, completion: .contentProcessed { [weak self] error in
                    if error != nil { self?.queue.async { self?.screenConnections.removeValue(forKey: key) } }
                })
            }
        }
    }

    /// Enable (non-nil code) or disable the opt-in "jam" control endpoint that
    /// lets others on the LAN add to Up Next. Gated by the session code.
    func setJam(code: String?, onEnqueue: ((URL) -> Void)?) {
        queue.async {
            self.jamCode = code
            self.onJamEnqueue = onEnqueue
            if code == nil { self.jamRateLimiter = JamRateLimiter() }
        }
    }

    func start() throws {
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params, on: .any)
        self.listener = listener
        let ready = DispatchSemaphore(value: 0)
        var failedError: NWError?
        listener.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            self.queue.async {
                self.connections[ObjectIdentifier(conn)] = conn
                conn.start(queue: self.queue)
                self.readRequest(on: conn, buffer: Data())
            }
        }
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.port = listener.port?.rawValue ?? 0
                ready.signal()
            case .failed(let error):
                failedError = error
                ready.signal()
            default:
                break
            }
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, port != 0 else {
            listener.cancel()
            self.listener = nil
            throw failedError ?? WallCastError.serverNotRunning
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        connections.values.forEach { $0.cancel() }
        connections.removeAll()
        files.removeAll()
        port = 0
    }

    /// Register a file and return its URL as reachable from the LAN.
    func register(fileURL: URL) throws -> URL {
        guard isRunning, port != 0 else { throw WallCastError.serverNotRunning }
        guard let ip = Self.primaryIPv4Address() else { throw WallCastError.serverNotRunning }
        let token = UUID().uuidString
        queue.sync { files[token] = fileURL }
        let ext = fileURL.pathExtension.isEmpty ? "bin" : fileURL.pathExtension
        guard let url = URL(string: "http://\(ip):\(port)/\(token)/file.\(ext)") else {
            throw WallCastError.serverNotRunning
        }
        return url
    }

    /// Register in-memory UTF-8 text content and return a URL the Chromecast can fetch.
    /// `mimeType` defaults to `text/vtt` for WebVTT subtitles.
    func registerText(_ text: String, mimeType: String = "text/vtt", ext: String = "vtt") throws -> URL {
        guard isRunning, port != 0 else { throw WallCastError.serverNotRunning }
        guard let ip = Self.primaryIPv4Address() else { throw WallCastError.serverNotRunning }
        guard let data = text.data(using: .utf8) else { throw WallCastError.serverNotRunning }
        let token = UUID().uuidString
        queue.sync { textFiles[token] = data }
        guard let url = URL(string: "http://\(ip):\(port)/\(token)/subtitles.\(ext)") else {
            throw WallCastError.serverNotRunning
        }
        return url
    }

    // MARK: - HTTP handling

    private func readRequest(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, complete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(data: buffer[..<headerEnd.lowerBound], encoding: .utf8) ?? ""
                self.handle(requestHead: head, on: conn)
            } else if error != nil || complete {
                self.close(conn)
            } else {
                self.readRequest(on: conn, buffer: buffer)
            }
        }
    }

    private func handle(requestHead: String, on conn: NWConnection) {
        let lines = requestHead.split(separator: "\r\n").map(String.init)
        guard let requestLine = lines.first else { return close(conn) }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return close(conn) }
        let method = String(parts[0]).uppercased()
        let path = String(parts[1])

        if path.hasPrefix("/jam") {
            return handleJam(path: path, on: conn)
        }

        if URLComponents(string: path)?.path == "/screen" {
            return handleScreenStream(path: path, on: conn)
        }

        guard method == "GET" || method == "HEAD" else {
            return respondAndClose(conn, head: "HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        }

        let token = path.split(separator: "/").first.map(String.init) ?? ""

        // In-memory text content (e.g. WebVTT for Chromecast subtitles).
        if let textData = textFiles[token] {
            let head = "HTTP/1.1 200 OK\r\nContent-Type: text/vtt\r\nContent-Length: \(textData.count)\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            var response = Data(head.utf8)
            response.append(textData)
            conn.send(content: response, completion: .contentProcessed { [weak self] _ in
                self?.close(conn)
            })
            return
        }

        guard let fileURL = files[token],
              let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fullSize = attrs[.size] as? Int else {
            return respondAndClose(conn, head: "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        }

        var byteRange = ByteRange(start: 0, end: fullSize - 1, isPartial: false)
        for line in lines.dropFirst() {
            let kv = line.split(separator: ":", maxSplits: 1)
            guard kv.count == 2, kv[0].trimmingCharacters(in: .whitespaces).lowercased() == "range" else { continue }
            let spec = kv[1].trimmingCharacters(in: .whitespaces)   // e.g. "bytes=0-" or "bytes=100-200"
            switch RangeRequest.parse(spec, fullSize: fullSize) {
            case .success(let parsed):
                byteRange = parsed
            case .failure:
                return respondAndClose(
                    conn,
                    head: "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(fullSize)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                )
            }
        }
        let length = byteRange.end - byteRange.start + 1

        let contentType = Self.mimeType(for: fileURL.pathExtension)
        var head = byteRange.isPartial ? "HTTP/1.1 206 Partial Content\r\n" : "HTTP/1.1 200 OK\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Content-Length: \(length)\r\n"
        head += "Accept-Ranges: bytes\r\n"
        if byteRange.isPartial { head += "Content-Range: bytes \(byteRange.start)-\(byteRange.end)/\(fullSize)\r\n" }
        head += "Connection: close\r\n"
        // DLNA hint headers improve compatibility with picky TVs.
        head += "transferMode.dlna.org: Streaming\r\n"
        head += "contentFeatures.dlna.org: \(MediaResourceDescriptor.dlnaContentFeatures)\r\n"
        head += "\r\n"

        conn.send(content: head.data(using: .utf8), completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            if method == "HEAD" {
                self.close(conn)
            } else {
                self.sendBody(of: fileURL, from: byteRange.start, remaining: length, on: conn)
            }
        })
    }

    /// Stream the file in chunks so large videos don't load into memory.
    private func sendBody(of fileURL: URL, from offset: Int, remaining: Int, on conn: NWConnection) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return close(conn) }
        try? handle.seek(toOffset: UInt64(offset))

        func pump(_ remaining: Int) {
            guard remaining > 0 else {
                try? handle.close()
                return close(conn)
            }
            let chunkSize = min(remaining, 256 * 1024)
            guard let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty else {
                try? handle.close()
                return close(conn)
            }
            conn.send(content: chunk, completion: .contentProcessed { [weak self] error in
                if error != nil {
                    try? handle.close()
                    self?.close(conn)
                } else {
                    pump(remaining - chunk.count)
                }
            })
        }
        pump(remaining)
    }

    private func handleScreenStream(path: String, on conn: NWConnection) {
        let requestToken = URLComponents(string: path)?.queryItems?.first(where: { $0.name == "token" })?.value
        guard isServingScreen, let requestToken, requestToken == screenToken else {
            return respondAndClose(conn, head: "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        }
        // Keep connection open; send headers then stream indefinitely.
        let headers = "HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nCache-Control: no-cache\r\nConnection: keep-alive\r\nTransfer-Encoding: chunked\r\n\r\n"
        conn.send(content: Data(headers.utf8), completion: .contentProcessed { [weak self] error in
            guard error == nil, let self else { return }
            self.queue.async {
                self.screenConnections[ObjectIdentifier(conn)] = conn
            }
        })
        // Detect client disconnect via receive: if the client closes, an error fires.
        func watchDisconnect() {
            conn.receive(minimumIncompleteLength: 1, maximumLength: 64) { [weak self] _, _, _, error in
                if error != nil {
                    self?.queue.async { self?.screenConnections.removeValue(forKey: ObjectIdentifier(conn)) }
                } else {
                    watchDisconnect()
                }
            }
        }
        watchDisconnect()
    }

    private func handleJam(path: String, on conn: NWConnection) {
        let requestPath = URLComponents(string: path)?.path ?? path

        // GET /jam — the guest join form. Only served while jam is on, so "off"
        // stays a closed door even to a curious browser.
        if requestPath == "/jam" || requestPath == "/jam/" {
            guard let jamCode, !jamCode.isEmpty else {
                return respondAndClose(conn, head: "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            }
            let body = Self.jamFormHTML
            return respondAndClose(
                conn,
                head: "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            )
        }

        // GET /jam/enqueue — the gated action. All policy lives in JamControl.
        // Rate-limit by remote IP before evaluating the code.
        let remoteIP: String
        if case .hostPort(let host, _) = conn.endpoint { remoteIP = "\(host)" } else { remoteIP = "?" }

        if jamRateLimiter.isLocked(remoteIP) {
            return respondAndClose(conn, head: "HTTP/1.1 429 Too Many Requests\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        }

        switch JamControl.evaluate(path: path, code: jamCode ?? "") {
        case .forbidden:
            respondAndClose(conn, head: "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        case .unauthorized:
            jamRateLimiter.recordFailure(remoteIP)
            respondAndClose(conn, head: "HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        case .rejected:
            respondAndClose(conn, head: "HTTP/1.1 422 Unprocessable Entity\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        case .enqueue(let url):
            jamRateLimiter.reset(remoteIP)
            onJamEnqueue?(url)
            let body = "queued\n"
            respondAndClose(
                conn,
                head: "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            )
        }
    }

    /// Zero-install guest page: a phone browser opens `/jam`, types the code and a
    /// media link, and the form GETs `/jam/enqueue`. No JS, no dependencies.
    private static let jamFormHTML = """
    <!doctype html><html lang="en"><head><meta charset="utf-8">\
    <meta name="viewport" content="width=device-width, initial-scale=1">\
    <title>WallCast Jam</title></head>\
    <body style="font-family:-apple-system,system-ui,sans-serif;max-width:24rem;margin:3rem auto;padding:0 1rem;color:#111">\
    <h2>Add to Up Next</h2>\
    <form action="/jam/enqueue" method="get">\
    <p>Session code<br><input name="code" inputmode="numeric" pattern="[0-9]*" required style="font-size:1.2rem;padding:.4rem"></p>\
    <p>Media link (http/https)<br><input name="url" type="url" placeholder="paste a media link" required style="width:100%;padding:.4rem"></p>\
    <button type="submit" style="padding:.5rem 1rem;font-size:1rem">Add</button>\
    </form></body></html>
    """

    private func respondAndClose(_ conn: NWConnection, head: String) {
        conn.send(content: head.data(using: .utf8), completion: .contentProcessed { [weak self] _ in
            self?.close(conn)
        })
    }

    private func close(_ conn: NWConnection) {
        conn.cancel()
        connections.removeValue(forKey: ObjectIdentifier(conn))
    }

    // MARK: - Helpers

    static func mimeType(for ext: String) -> String {
        MediaResourceDescriptor.mimeType(forExtension: ext)
    }

    /// Best-guess LAN IPv4 of this machine (Wi-Fi/Ethernet first).
    static func primaryIPv4Address() -> String? {
        var candidates: [(name: String, ip: String)] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                let name = String(cString: current.pointee.ifa_name)
                candidates.append((name, String(cString: host)))
            }
        }
        // Prefer en0/en1 (Wi-Fi/Ethernet); skip link-local 169.254.
        let preferred = candidates.filter { !$0.ip.hasPrefix("169.254.") }
        return (preferred.first { $0.name.hasPrefix("en") } ?? preferred.first)?.ip
    }
}
