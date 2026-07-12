//  DiscoveryHealthTests.swift
//  WallCastTests — pure empty-discovery verdict rules.
//  MIT License

import XCTest
@testable import WallCast

final class DiscoveryHealthTests: XCTestCase {
    func testPendingWhenNeverScanned() {
        XCTAssertEqual(
            DiscoveryHealth.assess(report: DiagnosticsReport(), deviceCount: 0, isDiscovering: false),
            .pending
        )
    }

    func testPendingWhileScanInFlight() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 0, isDiscovering: true),
            .pending
        )
    }

    func testPendingWhenScanStartedButNotFinished() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 0, isDiscovering: false),
            .pending
        )
    }

    func testSilentNetworkWhenFinishedScanHeardNoReplies() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        report.finishScan(devices: [])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 0, isDiscovering: false),
            .silentNetwork
        )
    }

    func testRepliesButNoDevicesWhenLocationsSeenButNothingUsable() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        report.recordLocation(URL(string: "http://192.168.1.50:8008/desc.xml")!)
        report.finishScan(devices: [])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 0, isDiscovering: false),
            .repliesButNoDevices
        )
    }

    func testDevicesFoundWinsOverEverything() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        report.finishScan(devices: [])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 2, isDiscovering: false),
            .devicesFound
        )
    }

    func testRescanReturnsToPendingWhileInFlight() {
        var report = DiagnosticsReport()
        report.startScan(searchTargets: ["ssdp:all"])
        report.finishScan(devices: [])
        report.startScan(searchTargets: ["ssdp:all"])
        XCTAssertEqual(
            DiscoveryHealth.assess(report: report, deviceCount: 0, isDiscovering: false),
            .pending
        )
    }
}
