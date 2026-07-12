//  MockUPnPDevice.swift
//  WallCastTests — in-process HTTP server that impersonates a UPnP device,
//  so e2e tests exercise the real URLSession/SOAP/XML code paths.
//  MIT License

import Foundation
import Network

final class MockUPnPDevice {
    typealias Route = (status: Int, contentType: String, body: String)

    struct RecordedRequest {
        let method: String
        let path: String
        let headers: [String: String]   // lowercased keys
        let body: String
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "wallcast.mockupnp")
    private let lock = NSLock()
    private var _requests: [RecordedRequest] = []
    private var routes: [String: Route]

    /// Dynamic handler — takes precedence over static routes when it returns non-nil.
    var handler: ((RecordedRequest) -> Route?)?

    var requests: [RecordedRequest] {
        lock.lock(); defer { lock.unlock() }
        return _requests
    }

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    init(routes: [String: Route]) throws {
        self.routes = routes
        // Note: binds all interfaces — setting requiredLocalEndpoint with port .any
        // makes listener.port report 0 on some OS versions. Tests connect via 127.0.0.1.
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        listener = try NWListener(using: params, on: .any)

        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            conn.start(queue: self.queue)
            self.read(conn: conn, buffer: Data())
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else {
            throw NSError(domain: "MockUPnPDevice", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "listener never became ready"])
        }
    }

    func stop() {
        listener.cancel()
    }

    func url(path: String) -> URL {
        URL(string: "http://127.0.0.1:\(port)\(path)")!
    }

    // MARK: - Request handling

    private func read(conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 128 * 1024) { [weak self] data, _, complete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }

            if let request = Self.parse(buffer: buffer) {
                self.respond(to: request, on: conn)
            } else if error != nil || complete {
                conn.cancel()
            } else {
                self.read(conn: conn, buffer: buffer)
            }
        }
    }

    /// Returns a complete request once headers + declared body length have arrived.
    private static func parse(buffer: Data) -> RecordedRequest? {
        guard let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(data: buffer[..<headerEnd.lowerBound], encoding: .utf8) ?? ""
        let lines = head.split(separator: "\r\n").map(String.init)
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let kv = line.split(separator: ":", maxSplits: 1)
            guard kv.count == 2 else { continue }
            headers[kv[0].trimmingCharacters(in: .whitespaces).lowercased()] =
                kv[1].trimmingCharacters(in: .whitespaces)
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyData = buffer[headerEnd.upperBound...]
        guard bodyData.count >= contentLength else { return nil }   // wait for full body

        return RecordedRequest(
            method: String(parts[0]),
            path: String(parts[1]),
            headers: headers,
            body: String(data: bodyData.prefix(contentLength), encoding: .utf8) ?? ""
        )
    }

    private func respond(to request: RecordedRequest, on conn: NWConnection) {
        lock.lock()
        _requests.append(request)
        lock.unlock()

        let route = handler?(request)
            ?? routes[request.path]
            ?? (404, "text/plain", "not found")

        let bodyData = route.body.data(using: .utf8) ?? Data()
        var head = "HTTP/1.1 \(route.status) \(route.status == 200 ? "OK" : "Status")\r\n"
        head += "Content-Type: \(route.contentType)\r\n"
        head += "Content-Length: \(bodyData.count)\r\n"
        head += "Connection: close\r\n\r\n"

        conn.send(content: head.data(using: .utf8)! + bodyData, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}

// MARK: - Canned SOAP responses

enum SOAPFixtures {
    static func emptyResponse(action: String, service: String = "urn:schemas-upnp-org:service:AVTransport:1") -> String {
        """
        <?xml version="1.0"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body><u:\(action)Response xmlns:u="\(service)"/></s:Body>
        </s:Envelope>
        """
    }

    static func response(action: String, service: String = "urn:schemas-upnp-org:service:AVTransport:1",
                         fields: [(String, String)]) -> String {
        let inner = fields.map { "<\($0.0)>\($0.1)</\($0.0)>" }.joined()
        return """
        <?xml version="1.0"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body><u:\(action)Response xmlns:u="\(service)">\(inner)</u:\(action)Response></s:Body>
        </s:Envelope>
        """
    }
}
