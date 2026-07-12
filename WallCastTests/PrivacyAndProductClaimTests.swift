//  PrivacyAndProductClaimTests.swift
//  WallCastTests — regression guards for trust claims.
//  MIT License

import XCTest

final class PrivacyAndProductClaimTests: XCTestCase {
    func testProductionCodeHasNoStoreKitAdOrAnalyticsSDKs() throws {
        let text = try productionText(includeProjectFile: true)
        let forbidden = [
            "StoreKit",
            "SKProduct",
            "Product.products",
            "inAppPurchase",
            "GoogleMobileAds",
            "Firebase",
            "Analytics",
            "AppCenter",
            "Sentry",
            "AppsFlyer",
            "Adjust",
            "FacebookCore",
            "AppTrackingTransparency",
            "AdSupport",
            "advertisingIdentifier",
        ]

        for token in forbidden {
            XCTAssertFalse(text.contains(token), "Production code/project contains forbidden trust-claim token: \(token)")
        }
    }

    func testProductionCodeHasNoPaywallOrCastCapCopy() throws {
        var text = try productionText(includeProjectFile: false).lowercased()
        for token in [
            "ksecattraccessibleafterfirstunlockthisdeviceonly",
        ] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        let forbidden = [
            "premium",
            "trial",
            "unlock",
            "upgrade",
            "paywall",
            "5 minutes",
            "20 minutes",
            "time cap",
            "cast limit",
            "duration cap",
        ]

        for token in forbidden {
            XCTAssertFalse(text.contains(token), "Production code contains cap/paywall language: \(token)")
        }
    }

    func testHardCodedHTTPURLsAreLANOrProtocolMetadataOnly() throws {
        let lines = try swiftSourceFiles()
            .flatMap { try String(contentsOf: $0).components(separatedBy: .newlines) }
            .filter { $0.contains("http://") || $0.contains("https://") }

        let disallowed = lines.filter { line in
            if line.contains("http://\\(") { return false }
            if line.contains("http://schemas.xmlsoap.org") { return false }
            if line.contains("http://purl.org") { return false }
            if line.contains("http://www.sec.co.kr") { return false }
            if line.contains("http://www.pv.com/pvns") { return false }
            if line.contains("http://127.0.0.1") { return false }
            if line.contains("https://api.opensubtitles.com/api/v1") { return false }
            if line.contains("https://www.opensubtitles.com") { return false }
            // The open-source repo link in the About screen is the app's differentiator,
            // not a tracking/analytics host — explicitly allowed.
            if line.contains("https://github.com/abhidya/WallCast") { return false }
            return true
        }

        XCTAssertTrue(disallowed.isEmpty, "Unexpected hard-coded remote URL lines: \(disallowed)")
    }

    private func productionText(includeProjectFile: Bool) throws -> String {
        var chunks = try swiftSourceFiles().map { try String(contentsOf: $0) }
        if includeProjectFile {
            chunks.append(try String(contentsOf: appRoot().appendingPathComponent("WallCast.xcodeproj/project.pbxproj")))
        }
        return chunks.joined(separator: "\n")
    }

    private func swiftSourceFiles() throws -> [URL] {
        let sourceRoot = appRoot().appendingPathComponent("WallCast")
        let enumerator = FileManager.default.enumerator(
            at: sourceRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return (enumerator?.compactMap { $0 as? URL } ?? [])
            .filter { $0.pathExtension == "swift" }
            .sorted { $0.path < $1.path }
    }

    private func appRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
