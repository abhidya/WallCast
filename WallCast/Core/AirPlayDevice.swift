//  AirPlayDevice.swift
//  WallCast
//  MIT License
//
//  Model for an AirPlay device discovered via mDNS _airplay._tcp.
//  Discovered by AirPlayDiscovery; cast target for AirPlaySession.
//  Not Codable — devices are always re-discovered via mDNS on launch.

import Foundation

struct AirPlayDevice: Identifiable, Equatable, Hashable {
    let id: String           // TXT record "deviceid" (MAC address, e.g. "aa:bb:cc:dd:ee:ff")
    let friendlyName: String // mDNS service instance name
    let model: String        // TXT record "model" (e.g. "AppleTV5,3")
    let serviceName: String  // mDNS service instance name (used in NWEndpoint.service)
}
