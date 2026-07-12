//  ChromecastTests.swift
//  WallCastTests
//  MIT License
//
//  Unit tests for ChromecastDevice, ChromecastDiscovery model, and
//  ChromecastSession state-machine helpers (pure/offline parts only).
//  End-to-end integration requires a real Chromecast (BLOCKER GATE).

import XCTest
@testable import WallCast

// MARK: - ChromecastDevice

final class ChromecastDeviceTests: XCTestCase {
    func testIdentityIsID() {
        let a = ChromecastDevice(id: "abc", friendlyName: "Living Room", model: "Chromecast 4K", serviceName: "LivingRoom")
        let b = ChromecastDevice(id: "abc", friendlyName: "Different Name", model: "Other", serviceName: "Foo")
        // Equatable compares all fields
        XCTAssertNotEqual(a, b)
        let c = ChromecastDevice(id: "abc", friendlyName: "Living Room", model: "Chromecast 4K", serviceName: "LivingRoom")
        XCTAssertEqual(a, c)
    }

    func testHashableConsistency() {
        let device = ChromecastDevice(id: "x1", friendlyName: "TV", model: "CC", serviceName: "TV._googlecast._tcp.local")
        var set = Set<ChromecastDevice>()
        set.insert(device)
        set.insert(device)
        XCTAssertEqual(set.count, 1)
    }

    func testDifferentDevicesAreNotEqual() {
        let a = ChromecastDevice(id: "aaa", friendlyName: "Kitchen", model: "Chromecast", serviceName: "Kitchen")
        let b = ChromecastDevice(id: "bbb", friendlyName: "Bedroom", model: "Chromecast", serviceName: "Bedroom")
        XCTAssertNotEqual(a, b)
    }
}

// MARK: - JSON string escaping (tested via CastProtocol integration)

final class CastMessageEscapingTests: XCTestCase {
    func testFramedMessageRoundTrips() {
        let original = CastMessage(
            sourceId: "sender-0",
            destinationId: "receiver-0",
            namespace: "urn:x-cast:com.google.cast.tp.heartbeat",
            payload: #"{"type":"PING"}"#
        )
        let framed = original.framed()
        // Framing: 4-byte big-endian length prefix + body.
        XCTAssertGreaterThan(framed.count, 4)
        let len = framed.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        XCTAssertEqual(framed.count, 4 + Int(len))

        // Decode the body.
        let body = framed.dropFirst(4)
        let decoded = CastMessage.parse(Data(body))
        XCTAssertEqual(decoded, original)
    }

    func testMultipleFramesInBuffer() {
        let msg1 = CastMessage(sourceId: "s", destinationId: "d", namespace: "ns", payload: "A")
        let msg2 = CastMessage(sourceId: "s", destinationId: "d", namespace: "ns", payload: "B")
        var reader = CastFrameReader()
        reader.append(msg1.framed())
        reader.append(msg2.framed())
        XCTAssertEqual(CastMessage.parse(reader.next()!)?.payload, "A")
        XCTAssertEqual(CastMessage.parse(reader.next()!)?.payload, "B")
        XCTAssertNil(reader.next())
    }

    func testPartialFrameBuffered() {
        let msg = CastMessage(sourceId: "s", destinationId: "d", namespace: "ns", payload: "Hello")
        let full = msg.framed()
        let half = full.count / 2
        var reader = CastFrameReader()
        reader.append(full.prefix(half))
        XCTAssertNil(reader.next(), "Partial frame must not be yielded")
        reader.append(full.dropFirst(half))
        XCTAssertNotNil(reader.next(), "Complete frame must be yielded after second chunk")
    }
}

// MARK: - ChromecastSession load-failure handling

/// Regression tests for LOAD_FAILED and MEDIA_STATUS/idleReason:ERROR.
/// Uses forceReadyState + handle() to inject Cast messages without a real device.
@MainActor
final class ChromecastSessionLoadFailureTests: XCTestCase {
    private let mediaNamespace = "urn:x-cast:com.google.cast.media"

    private func makeReadySession() -> ChromecastSession {
        let device = ChromecastDevice(id: "x", friendlyName: "TV", model: "CC", serviceName: "TV")
        let session = ChromecastSession(device: device)
        session.forceReadyState(sessionId: "sess-1", transportId: "transport-1")
        return session
    }

    private func injectMessage(_ session: ChromecastSession, type msgType: String, extra: String = "") {
        let payload = #"{"type":"\#(msgType)","requestId":1\#(extra.isEmpty ? "" : ",\(extra)")}"#
        session.handle(CastMessage(
            sourceId: "receiver-0",
            destinationId: "sender-0",
            namespace: mediaNamespace,
            payload: payload
        ))
    }

    func testLoadFailedMessageThrowsLoadFailedError() async throws {
        let session = makeReadySession()
        let loadTask = Task { try await session.load(
            url: URL(string: "https://example.com/v.mp4")!,
            contentType: "video/mp4", title: "Test"
        ) }
        await Task.yield()
        injectMessage(session, type: "LOAD_FAILED", extra: #""detailedErrorCode":3"#)
        do {
            try await loadTask.value
            XCTFail("Expected load() to throw ChromecastError.loadFailed")
        } catch let e as ChromecastError {
            guard case .loadFailed(let reason) = e else {
                return XCTFail("Wrong error case: \(e)")
            }
            XCTAssertTrue(reason.contains("3"), "detailedErrorCode should appear in reason; got: \(reason)")
        }
    }

    func testLoadFailedTransitionsSessionToFailed() async {
        let session = makeReadySession()
        let loadTask = Task { try? await session.load(
            url: URL(string: "https://example.com/v.mp4")!,
            contentType: "video/mp4", title: "Test"
        ) }
        await Task.yield()
        injectMessage(session, type: "LOAD_FAILED")
        _ = await loadTask.value
        guard case .failed = session.state else {
            return XCTFail("Session should be .failed after LOAD_FAILED; got \(session.state)")
        }
    }

    func testMediaStatusIdleErrorReasonThrowsLoadFailed() async throws {
        let session = makeReadySession()
        let loadTask = Task { try await session.load(
            url: URL(string: "https://example.com/v.mp4")!,
            contentType: "video/mp4", title: "Test"
        ) }
        await Task.yield()
        let statusPayload = #"{"type":"MEDIA_STATUS","requestId":1,"status":[{"playerState":"IDLE","idleReason":"ERROR","currentTime":0}]}"#
        session.handle(CastMessage(
            sourceId: "receiver-0",
            destinationId: "sender-0",
            namespace: mediaNamespace,
            payload: statusPayload
        ))
        do {
            try await loadTask.value
            XCTFail("Expected load() to throw on IDLE/ERROR status")
        } catch let e as ChromecastError {
            guard case .loadFailed = e else { XCTFail("Wrong error case: \(e)"); return }
        }
    }

    func testMediaStatusPlayingResolvesLoad() async throws {
        let session = makeReadySession()
        let loadTask = Task { try await session.load(
            url: URL(string: "https://example.com/v.mp4")!,
            contentType: "video/mp4", title: "Test"
        ) }
        await Task.yield()
        let statusPayload = #"{"type":"MEDIA_STATUS","requestId":1,"status":[{"playerState":"PLAYING","currentTime":0}]}"#
        session.handle(CastMessage(
            sourceId: "receiver-0",
            destinationId: "sender-0",
            namespace: mediaNamespace,
            payload: statusPayload
        ))
        try await loadTask.value  // should not throw
        XCTAssertEqual(session.state, .playing)
    }
}

// MARK: - ChromecastSession state machine

/// Verifies the initial state and that disconnect() transitions to .stopped.
/// Network-dependent states (connecting, launching, etc.) require a real device.
@MainActor
final class ChromecastSessionStateTests: XCTestCase {
    func testInitialStateIsIdle() {
        let device = ChromecastDevice(id: "x", friendlyName: "TV", model: "CC", serviceName: "TV")
        let session = ChromecastSession(device: device)
        XCTAssertEqual(session.state, .idle)
    }

    func testDisconnectTransitionsToStopped() {
        let device = ChromecastDevice(id: "x", friendlyName: "TV", model: "CC", serviceName: "TV")
        let session = ChromecastSession(device: device)
        session.disconnect()
        XCTAssertEqual(session.state, .stopped)
    }

    func testOnStateChangedFires() {
        let device = ChromecastDevice(id: "x", friendlyName: "TV", model: "CC", serviceName: "TV")
        let session = ChromecastSession(device: device)
        var observed: ChromecastSession.State?
        session.onStateChanged = { observed = $0 }
        session.disconnect()
        XCTAssertEqual(observed, .stopped)
    }

    func testStateEqualityCoversFailedCase() {
        let a = ChromecastSession.State.failed("network error")
        let b = ChromecastSession.State.failed("network error")
        let c = ChromecastSession.State.failed("other error")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}

// MARK: - Live network discovery (WALLCAST_LIVE_TESTS=1 only)

/// Requires a real Chromecast on the local network.
/// Run with: WALLCAST_LIVE_TESTS=1 xcodebuild test ...
final class ChromecastLiveDiscoveryTests: XCTestCase {
    private func skipUnlessLive() throws {
        // Pass -testenv WALLCAST_LIVE_TESTS=1 on Xcode 16+, or
        // export WALLCAST_LIVE_TESTS=1 from the scheme's "Arguments" env vars panel.
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["WALLCAST_LIVE_TESTS"] == "1",
            "Set WALLCAST_LIVE_TESTS=1 to run live Chromecast network tests"
        )
    }

    func testDiscoverLivingRoomTV2() throws {
        try skipUnlessLive()
        let found = XCTestExpectation(description: "Living Room TV 2 found via mDNS")
        let discovery = ChromecastDiscovery()
        discovery.onDevicesChanged = { devices in
            if devices.contains(where: { $0.friendlyName == "Living Room TV 2" }) {
                found.fulfill()
            }
        }
        discovery.start()
        wait(for: [found], timeout: 10)
        discovery.stop()
    }

    func testLivingRoomTV2HasExpectedFields() throws {
        try skipUnlessLive()
        var captured: ChromecastDevice?
        let found = XCTestExpectation(description: "Living Room TV 2 device captured")
        let discovery = ChromecastDiscovery()
        discovery.onDevicesChanged = { devices in
            if let device = devices.first(where: { $0.friendlyName == "Living Room TV 2" }) {
                captured = device
                found.fulfill()
            }
        }
        discovery.start()
        wait(for: [found], timeout: 10)
        discovery.stop()

        let device = try XCTUnwrap(captured)
        XCTAssertFalse(device.id.isEmpty, "id (TXT 'id') must be non-empty")
        XCTAssertFalse(device.serviceName.isEmpty, "serviceName must be non-empty")
        XCTAssertFalse(device.model.isEmpty, "model (TXT 'md') must be non-empty")
    }
}
