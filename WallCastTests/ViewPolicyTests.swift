//  ViewPolicyTests.swift
//  WallCastTests
//  MIT License
//
//  Pure view-layer policies extracted from NowPlayingView and the recovery
//  notices (C7): the subtitle section's six-way display priority, and the
//  recovery-action dispatch shared across views.

import XCTest
@testable import WallCast

final class SubtitleSectionStateTests: XCTestCase {
    func testSearchingBeatsEveryOtherState() {
        let state = SubtitleSectionState.resolve(
            isSearching: true,
            isLoading: true,
            loadError: "load",
            searchError: "search",
            hasResults: true,
            query: "The Show",
            hasRun: true
        )
        XCTAssertEqual(state, .searching(query: "The Show"))
    }

    func testLoadingBeatsErrorsAndResults() {
        let state = SubtitleSectionState.resolve(
            isSearching: false,
            isLoading: true,
            loadError: "load",
            searchError: "search",
            hasResults: true,
            query: "q",
            hasRun: true
        )
        XCTAssertEqual(state, .loading)
    }

    func testLoadErrorBeatsSearchError() {
        let state = SubtitleSectionState.resolve(
            isSearching: false,
            isLoading: false,
            loadError: "load failed",
            searchError: "search failed",
            hasResults: true,
            query: "q",
            hasRun: true
        )
        XCTAssertEqual(state, .loadError("load failed"))
    }

    func testSearchErrorShownWhenNoLoadError() {
        let state = SubtitleSectionState.resolve(
            isSearching: false,
            isLoading: false,
            loadError: nil,
            searchError: "search failed",
            hasResults: true,
            query: "q",
            hasRun: true
        )
        XCTAssertEqual(state, .searchError("search failed"))
    }

    func testEmptyMessagesFollowQueryAndHasRun() {
        XCTAssertEqual(
            SubtitleSectionState.resolve(isSearching: false, isLoading: false, loadError: nil, searchError: nil, hasResults: false, query: "", hasRun: false),
            .empty(message: "Choose a local video to search.")
        )
        XCTAssertEqual(
            SubtitleSectionState.resolve(isSearching: false, isLoading: false, loadError: nil, searchError: nil, hasResults: false, query: "The Show", hasRun: true),
            .empty(message: "No subtitle matches found.")
        )
        XCTAssertEqual(
            SubtitleSectionState.resolve(isSearching: false, isLoading: false, loadError: nil, searchError: nil, hasResults: false, query: "The Show", hasRun: false),
            .empty(message: "Ready to search The Show.")
        )
    }

    func testResultsShownWhenPresentAndIdle() {
        let state = SubtitleSectionState.resolve(
            isSearching: false,
            isLoading: false,
            loadError: nil,
            searchError: nil,
            hasResults: true,
            query: "q",
            hasRun: true
        )
        XCTAssertEqual(state, .results)
    }
}

final class RecoveryActionRouterTests: XCTestCase {
    func testRoutesHandledActionsToTheirEffects() {
        var fired = ""
        let router = RecoveryActionRouter(
            fallback: { fired = "fallback" },
            handlers: [
                .openDiagnostics: { fired = "diagnostics" },
                .resumePlayback: { fired = "resume" },
            ]
        )

        router(.openDiagnostics)
        XCTAssertEqual(fired, "diagnostics")

        router(.resumePlayback)
        XCTAssertEqual(fired, "resume")
    }

    func testRoutesUnhandledActionToFallback() {
        var fired = ""
        let router = RecoveryActionRouter(
            fallback: { fired = "fallback" },
            handlers: [.openDiagnostics: { fired = "diagnostics" }]
        )

        router(.loadLocalSubtitle)
        XCTAssertEqual(fired, "fallback")
    }
}

final class SubtitleStateTests: XCTestCase {
    private func sub(id: String, fileID: Int?) -> OpenSubtitlesSubtitle {
        OpenSubtitlesSubtitle(
            subtitleID: id, language: "en", fileID: fileID, fileName: "\(id).srt",
            release: "", downloadCount: 0, ratings: 0, points: 0, fromTrusted: false,
            hd: false, hearingImpaired: false, aiTranslated: false, machineTranslated: false,
            moviehashMatch: false, webpageURL: nil, score: 0
        )
    }

    func testPrepareSearchSeedsQueryWithoutMarkingItRun() {
        var state = SubtitleState()
        state.searchHasRun = true
        state.results = [sub(id: "a", fileID: 1)]
        state.searchError = "stale"

        state.prepareSearch(query: "The Show")

        XCTAssertEqual(state.searchQuery, "The Show")
        XCTAssertTrue(state.results.isEmpty)
        XCTAssertFalse(state.searchHasRun)
        XCTAssertNil(state.searchError)
    }

    func testClearForNewMediaResetsDisplayFields() {
        var state = SubtitleState()
        state.searchQuery = "x"
        state.results = [sub(id: "a", fileID: 1)]
        state.searchHasRun = true
        state.loadedName = "old.srt"

        state.clearForNewMedia()

        XCTAssertEqual(state.searchQuery, "")
        XCTAssertTrue(state.results.isEmpty)
        XCTAssertFalse(state.searchHasRun)
        XCTAssertNil(state.loadedName)
    }

    func testBestResultPrefersADownloadableEntry() {
        var state = SubtitleState()
        state.results = [sub(id: "a", fileID: nil), sub(id: "b", fileID: 42)]

        XCTAssertEqual(state.bestResult?.subtitleID, "b")
    }

    func testBestResultFallsBackToFirstWhenNoneDownloadable() {
        var state = SubtitleState()
        state.results = [sub(id: "a", fileID: nil)]

        XCTAssertEqual(state.bestResult?.subtitleID, "a")
    }

    func testClearAccountFeedbackLeavesQueryAndResults() {
        var state = SubtitleState()
        state.searchQuery = "keep"
        state.results = [sub(id: "a", fileID: 1)]
        state.searchError = "e1"
        state.loadError = "e2"
        state.quotaMessage = "q"

        state.clearAccountFeedback()

        XCTAssertNil(state.searchError)
        XCTAssertNil(state.loadError)
        XCTAssertNil(state.quotaMessage)
        XCTAssertEqual(state.searchQuery, "keep")
        XCTAssertEqual(state.results.count, 1)
    }
}
