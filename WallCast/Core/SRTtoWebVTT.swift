//  SRTtoWebVTT.swift
//  WallCast — Convert SRT subtitle text to WebVTT (required by Chromecast).
//  MIT License

import Foundation

enum SRTtoWebVTT {
    /// Convert SRT text to WebVTT. Handles the two differences:
    ///  1. WebVTT requires a "WEBVTT" header line.
    ///  2. SRT timestamps use comma as the decimal separator; WebVTT uses dot.
    static func convert(_ srt: String) -> String {
        let normalized = srt.replacingOccurrences(of: "\r\n", with: "\n")
                            .replacingOccurrences(of: "\r", with: "\n")
        // Replace comma-decimal in timestamp lines (e.g. 00:00:01,000 --> 00:00:02,500).
        let timestampPattern = #"(\d{2}:\d{2}:\d{2}),(\d{3})"#
        let vttBody: String
        if let regex = try? NSRegularExpression(pattern: timestampPattern) {
            let range = NSRange(normalized.startIndex..., in: normalized)
            vttBody = regex.stringByReplacingMatches(in: normalized, range: range,
                                                     withTemplate: "$1.$2")
        } else {
            vttBody = normalized
        }
        return "WEBVTT\n\n" + vttBody
    }
}
