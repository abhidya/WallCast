//  DiscoveryHealth.swift
//  WallCast — pure verdict for why discovery came back empty.
//  MIT License

import Foundation

/// Reads the last discovery scan and decides what an empty device list most
/// likely means, so the empty state can give targeted help instead of one
/// generic hint. Pure: no networking and no permission queries — macOS has
/// no public API to ask "is Local Network access denied?", but a denied
/// permission has a recognizable signature: the M-SEARCH datagrams never
/// leave the Mac, so a completed scan records zero SSDP replies.
enum DiscoveryHealth: Equatable {
    /// No scan has finished yet (never scanned, or one is in flight).
    case pending
    /// The scan produced usable devices; the empty state never shows this.
    case devicesFound
    /// A finished scan heard zero SSDP replies: either the network truly has
    /// no UPnP devices, or the Local Network permission is blocking
    /// multicast. Worth surfacing the permission check.
    case silentNetwork
    /// Devices replied but none yielded a usable renderer/server (description
    /// fetches failed) — point at Diagnostics, not at the permission.
    case repliesButNoDevices

    static func assess(report: DiagnosticsReport, deviceCount: Int, isDiscovering: Bool) -> DiscoveryHealth {
        if isDiscovering || report.scanEndedAt == nil { return .pending }
        if deviceCount > 0 { return .devicesFound }
        return report.discoveredLocations.isEmpty ? .silentNetwork : .repliesButNoDevices
    }
}
