//  SubtitleSectionState.swift
//  WallCast
//  MIT License
//
//  The subtitle section shows exactly one of six states, chosen by a fixed
//  priority. That priority used to live inline in NowPlayingView's body, untested.
//  As a pure value it is the test surface: feed the inputs, assert the state.

import Foundation

enum SubtitleSectionState: Equatable {
    case searching(query: String)
    case loading
    case loadError(String)
    case searchError(String)
    case empty(message: String)
    case results

    /// Resolve which state the subtitle section should show, in priority order:
    /// searching → loading → load error → search error → empty → results.
    static func resolve(
        isSearching: Bool,
        isLoading: Bool,
        loadError: String?,
        searchError: String?,
        hasResults: Bool,
        query: String,
        hasRun: Bool
    ) -> SubtitleSectionState {
        if isSearching { return .searching(query: query) }
        if isLoading { return .loading }
        if let loadError { return .loadError(loadError) }
        if let searchError { return .searchError(searchError) }
        if !hasResults { return .empty(message: emptyMessage(query: query, hasRun: hasRun)) }
        return .results
    }

    /// The guidance shown when there are no results yet.
    static func emptyMessage(query: String, hasRun: Bool) -> String {
        if query.isEmpty { return "Choose a local video to search." }
        if hasRun { return "No subtitle matches found." }
        return "Ready to search \(query)."
    }
}
