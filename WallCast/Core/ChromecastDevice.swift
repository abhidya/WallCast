//  ChromecastDevice.swift
//  WallCast
//  MIT License
//
//  Model for a Chromecast device discovered via mDNS _googlecast._tcp.
//  Discovered by ChromecastDiscovery; cast target for ChromecastSession.
//  Not Codable — devices are always re-discovered via mDNS on launch.

import Foundation

struct ChromecastDevice: Identifiable, Equatable, Hashable {
    let id: String           // TXT record "id" (UUID)
    let friendlyName: String // TXT record "fn"
    let model: String        // TXT record "md"
    let serviceName: String  // mDNS service instance name (used in NWEndpoint.service)
}
