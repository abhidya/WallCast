//  DeviceListTests.swift
//  WallCastTests
//  MIT License
//
//  The device-collection rules (C2) — scan-clear that keeps manual adds, LOCATION
//  dedupe, and merge/sort on upsert — used to be inline in CastController.

import XCTest
@testable import WallCast

final class DeviceListTests: XCTestCase {
    private func device(_ id: String, manual: Bool) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: id,
            manufacturer: "Maker",
            modelName: "Model",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.4/\(id).xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://10.0.0.4/\(id)/ctl")!
                )
            ],
            manuallyAdded: manual
        )
    }

    func testBeginScanDropsDiscoveredButKeepsManualDevices() {
        var list = DeviceList()
        list.replaceAll([device("manual", manual: true), device("auto", manual: false)])

        list.beginScan()

        XCTAssertEqual(list.devices.map(\.id), ["manual"])
    }

    func testShouldLoadDeduplicatesLocationsWithinAScan() {
        var list = DeviceList()
        let location = URL(string: "http://10.0.0.5/desc.xml")!

        XCTAssertTrue(list.shouldLoad(location: location))
        XCTAssertFalse(list.shouldLoad(location: location))

        list.beginScan()
        XCTAssertTrue(list.shouldLoad(location: location))
    }

    func testUpsertMergesByIDAndPreservesManualFlag() {
        var list = DeviceList()
        list.upsert(device("tv", manual: true))
        list.upsert(device("tv", manual: false))

        XCTAssertEqual(list.devices.count, 1)
        XCTAssertTrue(list.devices[0].manuallyAdded)
    }

    func testUpsertKeepsNewDevicesSortedByName() {
        var list = DeviceList()
        list.upsert(device("zebra", manual: false))
        list.upsert(device("apple", manual: false))

        XCTAssertEqual(list.devices.map(\.friendlyName), ["apple", "zebra"])
    }
}
