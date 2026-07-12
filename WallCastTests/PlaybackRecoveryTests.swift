//  PlaybackRecoveryTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class PlaybackRecoveryTests: XCTestCase {
    func testEquatableMatchesAllFields() {
        let a = PlaybackRecovery(rendererID: "tv", rendererName: "Living Room TV", resumePosition: 42)
        let b = PlaybackRecovery(rendererID: "tv", rendererName: "Living Room TV", resumePosition: 42)
        XCTAssertEqual(a, b)
    }

    func testDifferentRendererIDNotEqual() {
        let a = PlaybackRecovery(rendererID: "tv1", rendererName: "TV", resumePosition: 0)
        let b = PlaybackRecovery(rendererID: "tv2", rendererName: "TV", resumePosition: 0)
        XCTAssertNotEqual(a, b)
    }

    func testDifferentPositionNotEqual() {
        let a = PlaybackRecovery(rendererID: "tv", rendererName: "TV", resumePosition: 10)
        let b = PlaybackRecovery(rendererID: "tv", rendererName: "TV", resumePosition: 20)
        XCTAssertNotEqual(a, b)
    }

    func testNilMeansNoRecoveryPending() {
        let recovery: PlaybackRecovery? = nil
        XCTAssertFalse(AutocastPolicy.shouldAutoResume(
            recovery: recovery,
            rediscovered: DLNADevice(id: "tv", friendlyName: "TV", manufacturer: "",
                                     modelName: "", deviceType: "", location: URL(string: "http://10.0.0.1/d.xml")!,
                                     services: []),
            enabled: true
        ))
    }
}
