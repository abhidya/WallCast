//  SubtitleState.swift
//  WallCast
//  MIT License
//
//  The subtitle subsystem's display state — the ten fields that used to sit
//  loose on CastController. Bundling them into one value type with named
//  transitions gives subtitle state a single home (and a test surface), and
//  feeds the pure SubtitleSectionState policy (C7). The deep search/rank logic
//  lives in SubtitleSearch (C5); the network calls in OpenSubtitlesClient.

import Foundation

struct SubtitleState: Equatable {
    var searchQuery = ""
    var results: [OpenSubtitlesSubtitle] = []
    var searchError: String?
    var searchHasRun = false
    var isSearching = false
    var isLoading = false
    var loadingID: String?
    var loadedName: String?
    var loadError: String?
    var quotaMessage: String?

    /// The best downloadable result for "Use Best Match".
    var bestResult: OpenSubtitlesSubtitle? {
        results.first { $0.fileID != nil } ?? results.first
    }

    /// A new video is casting: seed the filename query but don't search yet.
    mutating func prepareSearch(query: String) {
        searchQuery = query
        results = []
        searchError = nil
        searchHasRun = false
        loadError = nil
        loadedName = nil
        quotaMessage = nil
    }

    /// New media that can't use subtitle search (photo/audio/server item).
    mutating func clearForNewMedia() {
        searchQuery = ""
        results = []
        searchError = nil
        searchHasRun = false
        loadError = nil
        loadedName = nil
        quotaMessage = nil
    }

    /// Account/credentials changed: drop stale errors and quota.
    mutating func clearAccountFeedback() {
        searchError = nil
        loadError = nil
        quotaMessage = nil
    }
}
