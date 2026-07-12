// Excluded from MAS builds — see AirPlaySession.swift for rationale.
#if !MAS_BUILD
//  AirPlayDiscovery.swift
//  WallCast
//  MIT License
//
//  mDNS browser for _airplay._tcp.local. Calls onDevicesChanged on the main
//  queue whenever the set of visible AirPlay devices changes.

import Foundation
import Network

/// Discovers AirPlay devices on the local network via Bonjour / mDNS.
/// Owned by CastController; start()/stop() called alongside DLNA and Chromecast discovery.
final class AirPlayDiscovery {
    /// Always called on DispatchQueue.main.
    var onDevicesChanged: (([AirPlayDevice]) -> Void)?

    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "wallcast.airplay.discovery")

    func start() {
        guard browser == nil else { return }
        let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(
            type: "_airplay._tcp",
            domain: "local."
        )
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: descriptor, using: params)
        browser = b

        b.browseResultsChangedHandler = { [weak self] results, _ in
            let devices = results.compactMap { result -> AirPlayDevice? in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                var deviceID = name
                var model = ""
                if case .bonjour(let record) = result.metadata {
                    let dict = record.dictionary
                    deviceID = dict["deviceid"] ?? name
                    model    = dict["model"] ?? ""
                }
                return AirPlayDevice(
                    id: deviceID,
                    friendlyName: name,
                    model: model,
                    serviceName: name
                )
            }
            DispatchQueue.main.async { self?.onDevicesChanged?(devices) }
        }

        b.stateUpdateHandler = { _ in }
        b.start(queue: queue)
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}
#endif // !MAS_BUILD
