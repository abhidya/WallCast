//  JamTests.swift
//  WallCastTests
//  MIT License
//
//  DLNA "jam": the pure request layer, and an end-to-end check that the embedded
//  HTTP server's /jam endpoint is code-gated and enqueues valid links.

import XCTest
@testable import WallCast

final class JamControlTests: XCTestCase {
    func testValidRequestEnqueuesTheLink() {
        XCTAssertEqual(
            JamControl.evaluate(
                path: "/jam/enqueue?code=1234&url=https%3A%2F%2Fhost.tv%2Fclip.mp4",
                code: "1234"),
            .enqueue(URL(string: "https://host.tv/clip.mp4")!))
    }

    func testWrongCodeIsUnauthorized() {
        XCTAssertEqual(
            JamControl.evaluate(path: "/jam/enqueue?code=0000&url=https%3A%2F%2Fh%2Fc.mp4", code: "1234"),
            .unauthorized)
    }

    func testEmptyServerCodeIsForbidden() {
        XCTAssertEqual(
            JamControl.evaluate(path: "/jam/enqueue?code=&url=https%3A%2F%2Fh%2Fc.mp4", code: ""),
            .forbidden)
    }

    func testRightCodeButNonStreamableLinkIsRejected() {
        XCTAssertEqual(
            JamControl.evaluate(path: "/jam/enqueue?code=1234&url=ftp%3A%2F%2Fh%2Fc.mp4", code: "1234"),
            .rejected)
    }

    func testRightCodeButMissingLinkIsRejected() {
        XCTAssertEqual(
            JamControl.evaluate(path: "/jam/enqueue?code=1234", code: "1234"),
            .rejected)
    }

    func testWrongPathIsUnauthorized() {
        XCTAssertEqual(
            JamControl.evaluate(path: "/jam/other?code=1234&url=https%3A%2F%2Fh%2Fc.mp4", code: "1234"),
            .unauthorized)
    }
}

private final class JamBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URL?
    var value: URL? { lock.lock(); defer { lock.unlock() }; return stored }
    func set(_ url: URL) { lock.lock(); stored = url; lock.unlock() }
}

final class JamE2ETests: XCTestCase {
    private var server: LocalFileServer!

    override func setUpWithError() throws {
        server = LocalFileServer()
        try server.start()
        XCTAssertNotEqual(server.port, 0, "jam server never became ready")
    }

    override func tearDownWithError() throws {
        server.stop()
    }

    private func jamURL(code: String, link: String) -> URL {
        var comps = URLComponents()
        comps.scheme = "http"
        comps.host = "127.0.0.1"
        comps.port = Int(server.port)
        comps.path = "/jam/enqueue"
        comps.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "url", value: link),
        ]
        return comps.url!
    }

    private func waitFor(_ condition: @escaping () -> Bool) async {
        for _ in 0..<100 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testJamEndpointEnqueuesWithTheRightCode() async throws {
        let received = JamBox()
        server.setJam(code: "1234") { url in received.set(url) }

        let (_, response) = try await URLSession.shared.data(from: jamURL(code: "1234", link: "https://host.tv/clip.mp4"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)

        await waitFor { received.value != nil }
        XCTAssertEqual(received.value?.absoluteString, "https://host.tv/clip.mp4")
    }

    func testJamEndpointRejectsTheWrongCode() async throws {
        server.setJam(code: "1234") { _ in }
        let (_, response) = try await URLSession.shared.data(from: jamURL(code: "0000", link: "https://h/c.mp4"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 401)
    }

    func testJamEndpointForbiddenWhenDisabled() async throws {
        let (_, response) = try await URLSession.shared.data(from: jamURL(code: "1234", link: "https://h/c.mp4"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 403)
    }

    func testJamEndpointRejectsRightCodeBadLink() async throws {
        server.setJam(code: "1234") { _ in XCTFail("bad link must not enqueue") }
        let (_, response) = try await URLSession.shared.data(from: jamURL(code: "1234", link: "ftp://h/c.mp4"))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 422)
    }

    func testJamFormServedWhenEnabledAndRefusedWhenOff() async throws {
        var comps = URLComponents()
        comps.scheme = "http"; comps.host = "127.0.0.1"; comps.port = Int(server.port); comps.path = "/jam"
        let formURL = comps.url!

        let (_, off) = try await URLSession.shared.data(from: formURL)
        XCTAssertEqual((off as? HTTPURLResponse)?.statusCode, 403)

        server.setJam(code: "1234") { _ in }
        let (body, on) = try await URLSession.shared.data(from: formURL)
        XCTAssertEqual((on as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("/jam/enqueue"))
    }
}

// MARK: - JamRateLimiter unit tests

final class JamRateLimiterTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)

    func testNotLockedWithNoHistory() {
        var rl = JamRateLimiter()
        XCTAssertFalse(rl.isLocked("1.2.3.4", at: t0))
    }

    func testLockedAfterMaxAttempts() {
        var rl = JamRateLimiter()
        for _ in 0..<5 { rl.recordFailure("1.2.3.4", at: t0) }
        XCTAssertTrue(rl.isLocked("1.2.3.4", at: t0))
    }

    func testNotLockedBeforeMaxAttempts() {
        var rl = JamRateLimiter()
        for _ in 0..<4 { rl.recordFailure("1.2.3.4", at: t0) }
        XCTAssertFalse(rl.isLocked("1.2.3.4", at: t0))
    }

    func testWindowExpiryUnlocks() {
        var rl = JamRateLimiter()
        for _ in 0..<5 { rl.recordFailure("1.2.3.4", at: t0) }
        XCTAssertTrue(rl.isLocked("1.2.3.4", at: t0))
        let afterWindow = t0.addingTimeInterval(61)
        XCTAssertFalse(rl.isLocked("1.2.3.4", at: afterWindow))
    }

    func testResetUnlocks() {
        var rl = JamRateLimiter()
        for _ in 0..<5 { rl.recordFailure("1.2.3.4", at: t0) }
        rl.reset("1.2.3.4")
        XCTAssertFalse(rl.isLocked("1.2.3.4", at: t0))
    }

    func testDifferentIPsAreIndependent() {
        var rl = JamRateLimiter()
        for _ in 0..<5 { rl.recordFailure("1.2.3.4", at: t0) }
        XCTAssertFalse(rl.isLocked("5.6.7.8", at: t0))
    }

    func testCountsAccumulateWithinWindow() {
        var rl = JamRateLimiter()
        for i in 0..<3 { rl.recordFailure("1.2.3.4", at: t0.addingTimeInterval(TimeInterval(i * 10))) }
        rl.recordFailure("1.2.3.4", at: t0.addingTimeInterval(30))
        rl.recordFailure("1.2.3.4", at: t0.addingTimeInterval(50))
        XCTAssertTrue(rl.isLocked("1.2.3.4", at: t0.addingTimeInterval(50)))
    }
}
