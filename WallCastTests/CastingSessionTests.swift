//  CastingSessionTests.swift
//  WallCastTests
//  MIT License
//
//  CastingSession's renderer-control seam (C4): with a fake transport injected,
//  the session's polling + transport lifecycle is testable without a live socket.

import XCTest
@testable import WallCast

@MainActor
final class CastingSessionTests: XCTestCase {
    private final class FakeTransport: AVTransportControlling, @unchecked Sendable {
        var state = PlaybackState(transportState: "PLAYING")
        private(set) var didPlay = false
        private(set) var didPause = false

        func setMedia(_ resource: MediaResourceDescriptor) async throws {}
        func play() async throws { didPlay = true }
        func pause() async throws { didPause = true }
        func stop() async throws {}
        func seek(to seconds: TimeInterval) async throws {}
        func setVolume(_ volume: Int) async throws {}
        func setMute(_ muted: Bool) async throws {}
        func playbackState() async throws -> PlaybackState { state }
    }

    private func renderer() -> DLNADevice {
        DLNADevice(
            id: "tv",
            friendlyName: "TV",
            manufacturer: "",
            modelName: "",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.9/d.xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://10.0.0.9/ctl")!
                )
            ]
        )
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<100 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    func testPollingDeliversRendererStateThroughTheSeam() async {
        let fake = FakeTransport()
        let session = CastingSession(makeTransportClient: { _ in fake })
        var received: PlaybackState?
        session.onPlaybackUpdate = { received = $0 }

        session.startPolling(renderer: renderer())
        await waitUntil { received != nil }
        session.stopPolling()

        XCTAssertEqual(received?.transportState, "PLAYING")
    }

    func testPlayRoutesThroughTheInjectedTransport() async throws {
        let fake = FakeTransport()
        let session = CastingSession(makeTransportClient: { _ in fake })
        session.startPolling(renderer: renderer())

        try await session.play()
        session.stopPolling()

        XCTAssertTrue(fake.didPlay)
    }
}
