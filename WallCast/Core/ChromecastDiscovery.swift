//  ChromecastDiscovery.swift
//  WallCast
//  MIT License
//
//  mDNS browser for _googlecast._tcp.local. Calls onDevicesChanged on the
//  main queue whenever the set of visible Chromecasts changes.

import Foundation
import Network

/// Discovers Chromecast devices on the local network via Bonjour / mDNS.
/// Owned by CastController; start()/stop() called alongside DLNA discovery.
final class ChromecastDiscovery {
    /// Always called on DispatchQueue.main.
    var onDevicesChanged: (([ChromecastDevice]) -> Void)?
    /// Called on DispatchQueue.main when the mDNS browser cannot run — most
    /// commonly because macOS Local Network access is denied. Without this,
    /// Chromecasts silently never appear and the user has nothing to act on.
    var onBrowseError: ((String) -> Void)?

    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "wallcast.chromecast.discovery")

    func start() {
        guard browser == nil else { return }
        let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(
            type: "_googlecast._tcp",
            domain: "local."
        )
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: descriptor, using: params)
        browser = b

        b.browseResultsChangedHandler = { [weak self] results, _ in
            let devices = results.compactMap { result -> ChromecastDevice? in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                var id = name
                var friendlyName = name
                var model = ""
                if case .bonjour(let record) = result.metadata {
                    let dict = record.dictionary
                    id = dict["id"] ?? name
                    friendlyName = dict["fn"] ?? name
                    model = dict["md"] ?? ""
                }
                return ChromecastDevice(
                    id: id,
                    friendlyName: friendlyName,
                    model: model,
                    serviceName: name
                )
            }
            DispatchQueue.main.async { self?.onDevicesChanged?(devices) }
        }

        b.stateUpdateHandler = { [weak self] state in
            let error: NWError?
            switch state {
            case .waiting(let e), .failed(let e): error = e
            default: error = nil
            }
            guard let error else { return }
            let message: String
            if case .dns(let code) = error, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
                message = "macOS is blocking local network access. Open System Settings > Privacy & Security > Local Network and allow WallCast."
            } else {
                message = "Chromecast search hit a network error: \(error.localizedDescription)"
            }
            DispatchQueue.main.async { self?.onBrowseError?(message) }
        }
        b.start(queue: queue)
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}
