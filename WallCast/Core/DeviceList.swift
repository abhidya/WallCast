//  DeviceList.swift
//  WallCast
//  MIT License
//
//  The discovered-and-manual device collection and the rules for maintaining it:
//  dedupe LOCATION responses within a scan, drop auto-discovered devices when a
//  fresh scan starts (keeping manual adds), and merge/sort on upsert. These rules
//  were inline in CastController; as a value type they get a single home and a
//  test surface. Scan timing, probing, diagnostics, and renderer selection stay
//  on the controller because they span discovery and casting.

import Foundation

struct DeviceList: Equatable {
    private(set) var devices: [DLNADevice] = []
    private var seenLocations: Set<URL> = []

    var renderers: [DLNADevice] { devices.filter { $0.kind == .renderer } }
    var servers: [DLNADevice] { devices.filter { $0.kind == .server } }
    var manualDevices: [DLNADevice] { devices.filter(\.manuallyAdded) }

    /// Replace the whole list (used to seed from persistence or test fixtures).
    mutating func replaceAll(_ devices: [DLNADevice]) {
        self.devices = devices
    }

    /// A new scan starts: forget seen LOCATIONs and drop auto-discovered devices,
    /// keeping the manually added ones.
    mutating func beginScan() {
        seenLocations.removeAll()
        devices.removeAll { !$0.manuallyAdded }
    }

    /// Returns true the first time a LOCATION URL is seen in the current scan, so
    /// the caller fetches each device description only once.
    mutating func shouldLoad(location: URL) -> Bool {
        guard !seenLocations.contains(location) else { return false }
        seenLocations.insert(location)
        return true
    }

    /// Insert a device, or merge it into the existing entry with the same id
    /// (preserving the manual-add flag). New devices keep the list sorted by name.
    mutating func upsert(_ device: DLNADevice) {
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            var merged = device
            merged.manuallyAdded = devices[index].manuallyAdded || device.manuallyAdded
            devices[index] = merged
        } else {
            devices.append(device)
            devices.sort { $0.friendlyName.localizedCaseInsensitiveCompare($1.friendlyName) == .orderedAscending }
        }
    }
}
