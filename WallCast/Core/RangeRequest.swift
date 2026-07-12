//  RangeRequest.swift
//  WallCast
//  MIT License
//
//  Pure RFC 7233 byte-range parsing. No networking; no I/O.

import Foundation

struct ByteRange {
    let start: Int
    let end: Int
    let isPartial: Bool
}

enum RangeParseResult {
    case success(ByteRange)
    case failure
}

enum RangeRequest {
    /// Parse a `Range:` header value (e.g. `"bytes=0-"`, `"bytes=100-200"`, `"bytes=-500"`)
    /// against a file of `fullSize` bytes.
    ///
    /// Returns `.success` with `isPartial == false` when the header is absent or covers the full
    /// file; `.failure` when the spec is syntactically invalid or out of range.
    static func parse(_ spec: String, fullSize: Int) -> RangeParseResult {
        guard fullSize > 0, spec.hasPrefix("bytes=") else {
            return .success(ByteRange(start: 0, end: max(0, fullSize - 1), isPartial: false))
        }
        let bounds = spec.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard bounds.count == 2 else { return .failure }

        let startText = bounds[0]
        let endText   = bounds[1]
        let lastByte  = fullSize - 1

        if startText.isEmpty {
            // Suffix range: bytes=-500
            guard let suffixLength = Int(endText), suffixLength > 0 else { return .failure }
            let start = max(0, fullSize - suffixLength)
            return .success(ByteRange(start: start, end: lastByte, isPartial: true))
        }

        guard let start = Int(startText), start >= 0, start < fullSize else { return .failure }
        let end = endText.isEmpty ? lastByte : min(Int(endText) ?? -1, lastByte)
        guard end >= start else { return .failure }
        return .success(ByteRange(start: start, end: end, isPartial: true))
    }
}
