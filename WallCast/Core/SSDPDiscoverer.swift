//  SSDPDiscoverer.swift
//  WallCast — SSDP (Simple Service Discovery Protocol) over UDP multicast.
//
//  Sends M-SEARCH to 239.255.255.250:1900 and collects unicast responses.
//  Responses arrive on the same local UDP port the search was sent from, so we
//  bind an NWListener to an ephemeral port and send the M-SEARCH from a
//  connection pinned to that same port. M-SEARCH *responses* are unicast, so
//  this works without the com.apple.developer.networking.multicast entitlement
//  on most networks. (Listening to NOTIFY broadcasts would need it.)
//
//  MIT License

import Foundation
import Network

final class SSDPDiscoverer: DeviceDiscovering {
    private let queue = DispatchQueue(label: "wallcast.ssdp")
    private var listener: NWListener?
    private var sendConnections: [NWConnection] = []
    private var inbound: [NWConnection] = []

    /// Called once per SSDP response with the LOCATION header URL.
    var onLocation: ((URL) -> Void)?

    static let searchTargets = [
        "urn:schemas-upnp-org:device:MediaRenderer:1",
        "urn:schemas-upnp-org:device:MediaServer:1",
        "ssdp:all",
    ]

    var searchTargets: [String] { Self.searchTargets }

    func start() throws {
        stop()
        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params, on: .any)
        self.listener = listener

        listener.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            self.queue.async {
                self.inbound.append(conn)
                conn.start(queue: self.queue)
                self.receive(on: conn)
            }
        }
        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state, let port = listener.port {
                self?.sendSearches(fromLocalPort: port)
            }
        }
        listener.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        sendConnections.forEach { $0.cancel() }
        sendConnections.removeAll()
        inbound.forEach { $0.cancel() }
        inbound.removeAll()
    }

    private func sendSearches(fromLocalPort port: NWEndpoint.Port) {
        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.any), port: port)

        let conn = NWConnection(
            host: NWEndpoint.Host("239.255.255.250"),
            port: NWEndpoint.Port(rawValue: 1900)!,
            using: params
        )
        sendConnections.append(conn)
        conn.stateUpdateHandler = { [weak self] state in
            guard case .ready = state, let self else { return }
            for target in Self.searchTargets {
                let msearch = [
                    "M-SEARCH * HTTP/1.1",
                    "HOST: 239.255.255.250:1900",
                    "MAN: \"ssdp:discover\"",
                    "MX: 2",
                    "ST: \(target)",
                    "", "",
                ].joined(separator: "\r\n")
                // Send each search twice; SSDP is lossy UDP.
                for delay in [0.0, 0.6] {
                    self.queue.asyncAfter(deadline: .now() + delay) {
                        conn.send(content: msearch.data(using: .utf8), completion: .contentProcessed { _ in })
                    }
                }
            }
        }
        conn.start(queue: queue)
    }

    private func receive(on conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, let text = String(data: data, encoding: .utf8) {
                if let location = Self.parseLocation(from: text) {
                    DispatchQueue.main.async { self.onLocation?(location) }
                }
            }
            if error == nil { self.receive(on: conn) }
        }
    }

    static func parseLocation(from response: String) -> URL? {
        for line in response.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            if parts[0].trimmingCharacters(in: .whitespaces).uppercased() == "LOCATION" {
                let value = parts[1].trimmingCharacters(in: .whitespaces)
                return URL(string: value)
            }
        }
        return nil
    }
}
