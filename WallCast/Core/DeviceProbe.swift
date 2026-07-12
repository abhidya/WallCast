//  DeviceProbe.swift
//  WallCast
//  MIT License

import Foundation

struct DeviceProbe: DeviceProbing {
    var httpClient: any HTTPClient = URLSessionHTTPClient.shared

    func probe(address: String) async throws -> DLNADevice {
        let candidates = Self.candidateURLs(for: address)
        guard !candidates.isEmpty else {
            throw WallCastError.badResponse("No UPnP device description found at \(address).")
        }

        for url in candidates {
            if let device = try? await DeviceDescriptionLoader.load(from: url, httpClient: httpClient) {
                var manual = device
                manual.manuallyAdded = true
                return manual
            }
        }
        throw WallCastError.badResponse("No UPnP device description found at \(address).")
    }

    static func candidateURLs(for address: String) -> [URL] {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        if !text.contains("://") { text = "http://\(text)" }

        guard let direct = URL(string: text) else { return [] }
        guard direct.path.isEmpty || direct.path == "/" else { return [direct] }

        let host = direct.host ?? text
        let ports = direct.port.map { [$0] } ?? [80, 8080, 49152, 49153, 1400, 8200, 2870, 9197]
        let paths = ["/description.xml", "/rootDesc.xml", "/dmr.xml", "/DeviceDescription.xml", "/MediaRenderer1.xml"]

        return ports.flatMap { port in
            paths.compactMap { URL(string: "http://\(host):\(port)\($0)") }
        }
    }
}
