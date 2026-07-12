//  SRTShift.swift
//  WallCast
//  MIT License
//
//  Pure SRT timestamp offset. Parses "HH:MM:SS,mmm --> HH:MM:SS,mmm" lines
//  and shifts every cue by the given number of seconds (positive = later,
//  negative = earlier; clamped to 0 so timestamps never go negative).
//  No external dependencies — the only test surface is the string → string transform.

import Foundation

enum SRTShift {
    /// Return `srtText` with every timestamp shifted by `seconds`.
    static func shift(_ srtText: String, by seconds: Double) -> String {
        guard seconds != 0 else { return srtText }
        let lines = srtText.components(separatedBy: "\n")
        return lines.map { line -> String in
            shiftedTimestampLine(line, by: seconds) ?? line
        }.joined(separator: "\n")
    }

    static func shift(_ data: Data, by seconds: Double) -> Data? {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return nil }
        return shift(text, by: seconds).data(using: .utf8)
    }

    // MARK: - Internals

    private static func shiftedTimestampLine(_ line: String, by seconds: Double) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let separatorRange = trimmed.range(of: " --> ")
        guard let sep = separatorRange else { return nil }

        let startStr = String(trimmed[trimmed.startIndex..<sep.lowerBound])
        let endStr   = String(trimmed[sep.upperBound...])

        guard let s = parseTimestamp(startStr), let e = parseTimestamp(endStr) else { return nil }
        return "\(formatTimestamp(max(0, s + seconds))) --> \(formatTimestamp(max(0, e + seconds)))"
    }

    private static func parseTimestamp(_ s: String) -> Double? {
        // Accept both "HH:MM:SS,mmm" and "HH:MM:SS.mmm"
        let norm = s.replacingOccurrences(of: ".", with: ",")
        let parts = norm.split(separator: ":") // HH, MM, SS,mmm
        guard parts.count == 3,
              let h = Double(parts[0]),
              let m = Double(parts[1]) else { return nil }
        let secParts = parts[2].split(separator: ",")
        guard secParts.count == 2,
              let sec = Double(secParts[0]),
              let ms = Double(secParts[1]) else { return nil }
        return h * 3600 + m * 60 + sec + ms / 1000
    }

    private static func formatTimestamp(_ t: Double) -> String {
        let totalMs = Int((t * 1000).rounded())
        let ms  = totalMs % 1000
        let sec = (totalMs / 1000) % 60
        let min = (totalMs / 60_000) % 60
        let hrs = totalMs / 3_600_000
        return String(format: "%02d:%02d:%02d,%03d", hrs, min, sec, ms)
    }
}
