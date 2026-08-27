//  PrivacyAndProductClaimTests.swift
//  WallCastTests — regression guards for trust claims.
//  MIT License

import XCTest

final class PrivacyAndProductClaimTests: XCTestCase {
    func testDeclaredDocumentTypesAreViewerRoles() throws {
        let plistURL = appRoot().appendingPathComponent("SupportingFiles.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        let documentTypes = try XCTUnwrap(plist["CFBundleDocumentTypes"] as? [[String: Any]])

        XCTAssertFalse(documentTypes.isEmpty)
        for documentType in documentTypes {
            XCTAssertEqual(documentType["CFBundleTypeRole"] as? String, "Viewer")
        }
    }

    func testHomeDropLocalFilesUseVisibleQuickCastRecovery() throws {
        let source = try deviceListViewSource()
        let body = try functionBody(named: "handleHomeDrop", in: source)
        let fileBranch = try substring(
            in: body,
            from: "if !fileURLs.isEmpty {",
            to: "} else if let first = webEntries.first"
        )

        XCTAssertTrue(
            fileBranch.contains("routeCastSource(fileURLs)"),
            "Local Finder drops must use the same renderer chooser/recovery route as Choose Files."
        )
        XCTAssertFalse(
            fileBranch.contains("controller.castEntry"),
            "Local Finder drops must not silently enqueue/cast through castEntry before renderer recovery is visible."
        )
    }

    func testDockOpenLocalFilesUseVisibleQuickCastRecovery() throws {
        let source = try wallCastAppSource()
        let body = try functionBody(
            startingWith: "func application(_ application: NSApplication, open urls: [URL])",
            in: source
        )
        let mediaBranch = try substring(
            in: body,
            from: "if !mediaFiles.isEmpty {",
            to: "for url in playlistFiles"
        )

        XCTAssertTrue(
            mediaBranch.contains("postExternalMediaOpen(mediaFiles)"),
            "Dock/Finder-opened media files must route through the main window's visible quick-cast recovery."
        )
        XCTAssertFalse(
            mediaBranch.contains("controller.castEntry"),
            "Dock/Finder-opened media files must not silently enqueue through castEntry before renderer recovery is visible."
        )

        let postBody = try functionBody(named: "postExternalMediaOpen", in: source)
        XCTAssertTrue(
            postBody.contains("ExternalMediaOpenBridge.shared.requestMainWindow()"),
            "Dock/Finder-opened media must reopen the main window before posting visible recovery work."
        )
    }

    func testExternalOpenRendererSelectionDismissesChooser() throws {
        let source = try wallCastAppSource()
        let body = try functionBody(named: "castExternallyOpenedFiles", in: source)

        XCTAssertTrue(
            body.contains("showExternalRendererChooser = false"),
            "Choosing a renderer must dismiss the external-open recovery sheet before casting begins."
        )
    }

    func testQuickCastImporterSurfacesPickerFailures() throws {
        let source = try deviceListViewSource()
        let fileImporterBlock = try substring(
            in: source,
            from: ".fileImporter(\n            isPresented: $showQuickCastFilePicker",
            to: ".fileImporter(\n            isPresented: $showFolderEnqueue"
        )
        let handlerBody = try functionBody(named: "handleQuickCastImport", in: source)

        XCTAssertTrue(fileImporterBlock.contains("handleQuickCastImport(result)"))
        XCTAssertTrue(handlerBody.contains("case .failure(let error):"))
        XCTAssertTrue(handlerBody.contains("controller.lastError = \"Could not choose files: \\(error.localizedDescription)\""))
    }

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
            .flatMap { try String(contentsOf: $0, encoding: .utf8).components(separatedBy: .newlines) }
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
            // Apple requested a stable sample link for App Review. The shipped,
            // visibly-labelled review demo uses Apple's own HLS example only.
            if line.contains("https://devstreaming-cdn.apple.com/videos/streaming/examples/") { return false }
            return true
        }

        XCTAssertTrue(disallowed.isEmpty, "Unexpected hard-coded remote URL lines: \(disallowed)")
    }

    private func deviceListViewSource() throws -> String {
        try String(contentsOf: appRoot().appendingPathComponent("WallCast/Views/DeviceListView.swift"), encoding: .utf8)
    }

    private func wallCastAppSource() throws -> String {
        try String(contentsOf: appRoot().appendingPathComponent("WallCast/WallCastApp.swift"), encoding: .utf8)
    }

    private func functionBody(named name: String, in source: String) throws -> String {
        try functionBody(startingWith: "private func \(name)", in: source)
    }

    private func functionBody(startingWith marker: String, in source: String) throws -> String {
        guard let signature = source.range(of: marker) else {
            XCTFail("Missing function marker: \(marker)")
            return ""
        }
        guard let openingBrace = source[signature.lowerBound...].firstIndex(of: "{") else {
            XCTFail("Missing opening brace for \(marker)")
            return ""
        }

        var depth = 0
        var index = openingBrace
        while index < source.endIndex {
            switch source[index] {
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return String(source[openingBrace...index])
                }
            default:
                break
            }
            index = source.index(after: index)
        }
        XCTFail("Missing closing brace for \(marker)")
        return ""
    }

    private func substring(in source: String, from start: String, to end: String) throws -> String {
        guard let startRange = source.range(of: start) else {
            XCTFail("Missing start marker: \(start)")
            return ""
        }
        guard let endRange = source.range(of: end, range: startRange.upperBound..<source.endIndex) else {
            XCTFail("Missing end marker: \(end)")
            return ""
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    private func productionText(includeProjectFile: Bool) throws -> String {
        var chunks = try swiftSourceFiles().map { try String(contentsOf: $0, encoding: .utf8) }
        if includeProjectFile {
            chunks.append(try String(contentsOf: appRoot().appendingPathComponent("WallCast.xcodeproj/project.pbxproj"), encoding: .utf8))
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
