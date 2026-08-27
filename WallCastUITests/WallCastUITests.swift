//  WallCastUITests.swift
//  WallCastUITests
//  MIT License

import AppKit
import XCTest

final class WallCastUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    private func launch(arguments: [String] = []) {
        app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["--wallcast-ui-empty"] + arguments
        // macOS 26 blocks in-process activation for apps with a MenuBarExtra scene,
        // so app.launch() can time out waiting for .runningForeground. Capture the
        // known failure as non-strict expected (no-op when activation succeeds) so
        // continueAfterFailure = false doesn't abort the test.
        let opts = XCTExpectedFailure.Options.nonStrict()
        XCTExpectFailure("macOS 26 activation restriction for menu-bar apps", options: opts) {
            app.launch()
        }
        if !app.wait(for: .runningForeground, timeout: 5) {
            app.activate()
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement) {
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<6 where !element.isHittable {
            scrollView.swipeUp()
        }
    }

    private func waitForButton(identifier: String, timeout: TimeInterval = 5) -> XCUIElement {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: timeout))
        return button
    }

    private func tapButton(label: String, timeout: TimeInterval = 5) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: timeout))
        button.tap()
    }

    private func waitForText(_ label: String, timeout: TimeInterval = 5) -> XCUIElement {
        let text = app.staticTexts[label]
        XCTAssertTrue(text.waitForExistence(timeout: timeout))
        return text
    }

    func testFirstRunShowsMinimalRecoveryActions() {
        launch()

        XCTAssertTrue(app.buttons["home.castLocalMediaButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.importWallMapperManifestButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No devices found yet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["empty.searchAgainButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["empty.addTVManuallyButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["empty.diagnosticsButton"].waitForExistence(timeout: 5))

        XCTAssertFalse(app.staticTexts["Cast to (renderers)"].exists)
        XCTAssertFalse(app.staticTexts["Browse (media servers)"].exists)
        XCTAssertFalse(app.staticTexts["Other UPnP devices"].exists)
    }

    func testManualAddPromptUsesHumanCopy() {
        launch(arguments: ["--wallcast-ui-show-manual-add"])

        let prompt = app.sheets.firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(prompt.staticTexts["Add TV Manually"].exists)
        XCTAssertEqual(prompt.textFields.firstMatch.placeholderValue, "TV IP address, like 192.168.1.50")
        XCTAssertTrue(prompt.staticTexts["Enter the TV or projector IP address. Advanced users can paste a setup URL."].exists)
        XCTAssertFalse(prompt.staticTexts["full description URL"].exists)
    }

    func testAboutShowsTrustCopyWithoutPaidGates() {
        launch(arguments: ["--wallcast-ui-show-about"])

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["WallCast"].exists)
        XCTAssertTrue(sheet.staticTexts["Free, open-source casting for TVs and projectors"].exists)
        XCTAssertTrue(sheet.staticTexts["No ads, ever"].exists)
        XCTAssertTrue(sheet.staticTexts["No subscriptions or in-app purchases"].exists)
        XCTAssertTrue(sheet.staticTexts["No tracking - zero data collected"].exists)
        XCTAssertTrue(sheet.staticTexts["Pause, seek, and volume are free"].exists)
        XCTAssertTrue(sheet.staticTexts["Add a TV manually when search fails"].exists)
        XCTAssertTrue(sheet.staticTexts["MIT licensed and open source"].exists)
        XCTAssertTrue(sheet.buttons["Done"].waitForExistence(timeout: 3))

        for blockedCopy in ["Premium", "Upgrade", "Trial", "Unlock", "Paywall"] {
            let matchingCopy = sheet.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] %@", blockedCopy))
                .firstMatch
            XCTAssertFalse(matchingCopy.exists)
        }
    }

    func testDiscoveryNoticeAddTVCTAOpensManualPrompt() {
        launch(arguments: ["--wallcast-ui-discovery-error-fixture"])

        XCTAssertTrue(app.staticTexts["Make sure your TV or projector is on and connected to the same Wi-Fi as this device."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Search Again"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add TV Manually"].waitForExistence(timeout: 5))

        tapButton(label: "Add TV Manually")

        let prompt = app.sheets.firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(prompt.staticTexts["Add TV Manually"].exists)
        XCTAssertEqual(prompt.textFields.firstMatch.placeholderValue, "TV IP address, like 192.168.1.50")
    }

    func testControlNoticeDiagnosticsCTAOpensReport() {
        launch(arguments: ["--wallcast-ui-control-error-fixture"])

        XCTAssertTrue(app.staticTexts["Could not reach the TV"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The device did not accept the command. Make sure it is awake and on the same Wi-Fi, then try again."].exists)
        XCTAssertTrue(app.buttons["Diagnostics"].waitForExistence(timeout: 5))

        tapButton(label: "Diagnostics")

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["Needs attention"].exists)
        XCTAssertTrue(sheet.staticTexts["Stop failed"].exists)
        XCTAssertTrue(sheet.staticTexts["Living Room TV: Device rejected the command: 701 Transition not available"].exists)
    }

    func testDiagnosticsSheetShowsSummaryDetailsAndCopiesReport() {
        launch(arguments: ["--wallcast-ui-diagnostics-fixture", "--wallcast-ui-show-diagnostics"])

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["1 TVs/projectors found"].exists)
        XCTAssertTrue(sheet.staticTexts["Needs attention"].exists)
        XCTAssertTrue(sheet.staticTexts["Stop failed"].exists)
        XCTAssertTrue(sheet.staticTexts["Living Room TV: Device rejected the command: 701 Transition not available"].exists)
        XCTAssertFalse(sheet.staticTexts["urn:schemas-upnp-org:device:MediaRenderer:1"].exists)

        let details = sheet.buttons["diagnostics.technicalDetailsButton"]
        XCTAssertTrue(details.waitForExistence(timeout: 2))
        details.tap()
        XCTAssertTrue(sheet.staticTexts["urn:schemas-upnp-org:device:MediaRenderer:1"].waitForExistence(timeout: 2))
        XCTAssertTrue(sheet.staticTexts["http://127.0.0.1:8008/rootDesc.xml"].exists)

        sheet.buttons["diagnostics.copyReportButton"].tap()
        XCTAssertTrue(sheet.buttons["Copied"].waitForExistence(timeout: 2))
    }

    func testQuickCastSingleRendererFixtureStartsCastWithoutPicker() {
        launch(arguments: ["--wallcast-ui-quick-cast-single-renderer-fixture"])

        XCTAssertTrue(app.staticTexts["WallCastQuickCastFixture.mp4"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["From video name: WallCastQuickCastFixture"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Choose TV or projector"].exists)
    }

    func testQuickCastWithoutRendererShowsRecoveryChooser() {
        launch(arguments: ["--wallcast-ui-quick-cast-no-renderer-fixture"])

        _ = waitForText("Choose TV or projector")
        XCTAssertTrue(app.staticTexts["rendererChooser.emptyState"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Search Again"].exists)
        XCTAssertTrue(app.textFields["TV IP address, like 192.168.1.50"].exists)
    }

    func testQuickCastTwoRendererFixtureShowsChooserThenStartsCast() {
        launch(arguments: ["--wallcast-ui-quick-cast-two-renderer-fixture"])

        _ = waitForText("Choose TV or projector")
        let livingRoom = waitForButton(identifier: "rendererChooser.renderer.uuid-wallcast-ui-quick-cast-living-room")
        let officeProjector = waitForButton(identifier: "rendererChooser.renderer.uuid-wallcast-ui-quick-cast-office")
        XCTAssertTrue(livingRoom.label.contains("Living Room TV"))
        XCTAssertTrue(officeProjector.label.contains("Office Projector"))

        officeProjector.tap()

        XCTAssertTrue(app.staticTexts["WallCastQuickCastFixture.mp4"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["From video name: WallCastQuickCastFixture"].waitForExistence(timeout: 5))
    }

    func testClosedMainWindowCanBeReopenedFromWindowMenu() {
        launch()

        let mainWindow = app.windows.firstMatch
        XCTAssertTrue(mainWindow.waitForExistence(timeout: 5))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(mainWindow.waitForNonExistence(timeout: 5))

        app.menuBars.menuBarItems["Window"].click()
        let showWallCast = app.menuItems["Show WallCast"]
        XCTAssertTrue(showWallCast.waitForExistence(timeout: 3))
        showWallCast.click()

        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5))
    }

    func testReviewDemoCommandOpensClearlyLabelledPrepopulatedWindow() {
        launch()

        app.menuBars.menuBarItems["Help"].click()
        let openReviewDemo = app.menuItems["Open Review Demo"]
        XCTAssertTrue(openReviewDemo.waitForExistence(timeout: 3))
        openReviewDemo.click()

        XCTAssertTrue(app.staticTexts["Review Demo — Simulated Devices"].waitForExistence(timeout: 5))
        let demoTV = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "Review Demo TV (simulated)"))
            .firstMatch
        let demoProjector = app.buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "Review Demo Projector (simulated)"))
            .firstMatch
        XCTAssertTrue(demoTV.waitForExistence(timeout: 5))
        XCTAssertTrue(demoProjector.exists)

        demoTV.click()

        XCTAssertTrue(app.staticTexts["WallCast Review Sample"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Apple HLS Sample Stream"].exists)
    }

    func testReviewDemoURLSchemeOpensClearlyLabelledWindow() {
        launch()

        XCTAssertTrue(NSWorkspace.shared.open(URL(string: "wallcast://demo")!))

        XCTAssertTrue(app.staticTexts["Review Demo — Simulated Devices"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons
                .matching(NSPredicate(format: "label CONTAINS %@", "Review Demo TV (simulated)"))
                .firstMatch
                .waitForExistence(timeout: 5)
        )
    }

    func testOpenSubtitlesFixtureShowsFilenameSearchRankedResultsAndLoadsBest() {
        launch(arguments: ["--wallcast-ui-subtitles-fixture"])

        XCTAssertTrue(app.staticTexts["The.Show.S02E03.mkv"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["From video name: The Show S02E03"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Search Again"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Choose Subtitle File"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Use Best Match"].waitForExistence(timeout: 5))

        XCTAssertTrue(app.staticTexts["#1"].exists)
        XCTAssertTrue(app.staticTexts["The Show S02E03 WEB"].exists)
        XCTAssertTrue(app.staticTexts["Best Match"].exists)
        XCTAssertTrue(app.staticTexts["EN"].exists)
        XCTAssertTrue(app.staticTexts["Exact"].exists)
        XCTAssertTrue(app.staticTexts["Trusted"].exists)
        XCTAssertTrue(app.staticTexts["Different Movie Machine"].exists)
        XCTAssertTrue(app.buttons["Load"].exists)

        let useBest = app.buttons["Use Best Match"]
        scrollUntilHittable(useBest)
        useBest.tap()

        XCTAssertTrue(app.staticTexts["The.Show.S02E03.WEB.srt"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["98 downloads left"].waitForExistence(timeout: 5))
    }
}
