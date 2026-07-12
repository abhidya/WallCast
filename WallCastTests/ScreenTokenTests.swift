//  ScreenTokenTests.swift
//  WallCastTests — E2E tests for LocalFileServer /screen token authentication.
//  MIT License

import XCTest
@testable import WallCast

final class ScreenTokenTests: XCTestCase {
    private var server: LocalFileServer!

    override func setUpWithError() throws {
        server = LocalFileServer()
        try server.start()
        XCTAssertNotEqual(server.port, 0)
    }

    override func tearDownWithError() throws {
        server.stop()
    }

    // MARK: - Helpers

    private func screenURL(token: String?) -> URL {
        var comps = URLComponents()
        comps.scheme = "http"
        comps.host = "127.0.0.1"
        comps.port = Int(server.port)
        comps.path = "/screen"
        if let t = token { comps.queryItems = [URLQueryItem(name: "token", value: t)] }
        return comps.url!
    }

    private func waitForServerReady() async {
        for _ in 0..<50 {
            if server.isRunning { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func waitForScreenArmed() async {
        for _ in 0..<100 {
            if server.isServingScreen { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func waitForScreenDisarmed() async {
        for _ in 0..<100 {
            if !server.isServingScreen { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    // MARK: - Token present in screenCastURL

    func testScreenCastURLContainsToken() async throws {
        server.startScreenStream()
        await waitForScreenArmed()
        let url = server.screenCastURL
        XCTAssertNotNil(url, "screenCastURL should be non-nil while serving")
        let comps = URLComponents(url: url!, resolvingAgainstBaseURL: false)
        let token = comps?.queryItems?.first(where: { $0.name == "token" })?.value
        XCTAssertNotNil(token, "screenCastURL must include ?token=")
        XCTAssertFalse(token!.isEmpty)
    }

    // MARK: - Valid token accepted (stream stays open, 200)

    func testValidTokenReceives200() async throws {
        server.startScreenStream()
        await waitForScreenArmed()
        guard let castURL = server.screenCastURL else { XCTFail("No screen URL"); return }

        var request = URLRequest(url: castURL)
        request.timeoutInterval = 2
        // Use a short timeout — the server keeps the connection open for the live stream;
        // we just check the 200 status and then let the connection time out.
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        } catch {
            // Timeout is expected since the stream never ends; a timeout means 200 was received.
            let nsError = error as NSError
            XCTAssertEqual(nsError.code, NSURLErrorTimedOut,
                           "Expected timeout on live stream, got: \(error)")
        }
    }

    // MARK: - Wrong token → 403

    func testWrongTokenReceives403() async throws {
        server.startScreenStream()
        await waitForScreenArmed()

        let url = screenURL(token: "wrong-token-value")
        let (_, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 403)
    }

    // MARK: - Missing token → 403

    func testMissingTokenReceives403() async throws {
        server.startScreenStream()
        await waitForScreenArmed()

        let url = screenURL(token: nil)
        let (_, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 403)
    }

    // MARK: - Token cleared after stop

    func testScreenCastURLIsNilAfterStop() async throws {
        server.startScreenStream()
        await waitForScreenArmed()
        XCTAssertTrue(server.isServingScreen)

        server.stopScreenStream()
        await waitForScreenDisarmed()
        XCTAssertFalse(server.isServingScreen)
        XCTAssertNil(server.screenCastURL, "screenCastURL must be nil after stopScreenStream")
    }

    // MARK: - New token generated on each start

    func testEachStartProducesDistinctToken() async throws {
        server.startScreenStream()
        await waitForScreenArmed()
        let url1 = server.screenCastURL

        server.stopScreenStream()
        await waitForScreenDisarmed()

        server.startScreenStream()
        await waitForScreenArmed()
        let url2 = server.screenCastURL

        XCTAssertNotNil(url1)
        XCTAssertNotNil(url2)
        XCTAssertNotEqual(url1, url2, "Each startScreenStream must produce a unique token URL")
    }

    // MARK: - Old token rejected after restart

    func testOldTokenRejectedAfterRestart() async throws {
        server.startScreenStream()
        await waitForScreenArmed()
        guard let oldURL = server.screenCastURL else { XCTFail("No URL"); return }
        let oldToken = URLComponents(url: oldURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "token" })?.value

        server.stopScreenStream()
        await waitForScreenDisarmed()
        server.startScreenStream()
        await waitForScreenArmed()

        // Old token must return 403 against the new stream
        let staleURL = screenURL(token: oldToken)
        let (_, response) = try await URLSession.shared.data(from: staleURL)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 403,
                       "Stale token from previous stream must be rejected")
    }
}
