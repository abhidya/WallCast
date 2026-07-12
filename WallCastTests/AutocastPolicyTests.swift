//  AutocastPolicyTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class AutocastPolicyTests: XCTestCase {
    private func device(_ id: String) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: id,
            manufacturer: "",
            modelName: "",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.7/\(id).xml")!,
            services: []
        )
    }

    private func recovery(_ rendererID: String) -> PlaybackRecovery {
        PlaybackRecovery(rendererID: rendererID, rendererName: rendererID, resumePosition: 12)
    }

    func testResumesWhenTheLostRendererReappears() {
        XCTAssertTrue(AutocastPolicy.shouldAutoResume(recovery: recovery("tv"), rediscovered: device("tv"), enabled: true))
    }

    func testIgnoresADifferentRenderer() {
        XCTAssertFalse(AutocastPolicy.shouldAutoResume(recovery: recovery("tv"), rediscovered: device("other"), enabled: true))
    }

    func testDisabledAutocastNeverResumes() {
        XCTAssertFalse(AutocastPolicy.shouldAutoResume(recovery: recovery("tv"), rediscovered: device("tv"), enabled: false))
    }

    func testNoPendingRecoveryNeverResumes() {
        XCTAssertFalse(AutocastPolicy.shouldAutoResume(recovery: nil, rediscovered: device("tv"), enabled: true))
    }
}
