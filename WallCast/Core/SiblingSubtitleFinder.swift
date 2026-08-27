//  SiblingSubtitleFinder.swift
//  WallCast — locate subtitle sidecars next to a local video file.
//  MIT License

import Foundation

enum SiblingSubtitleFinder {
    static let subtitleExtensions: Set<String> = ["srt", "vtt", "ass", "ssa", "sub"]

    /// Find subtitle sidecar files in the same directory as `videoURL`, ranked best-first.
    /// `preferredLanguages` controls which language tags score highest (default: English).
    /// Returns an empty array when the directory is inaccessible or contains no matches.
    static func find(for videoURL: URL, preferredLanguages: [String] = ["en", "eng", "english"]) -> [URL] {
        let dir = videoURL.deletingLastPathComponent()
        let base = videoURL.deletingPathExtension().lastPathComponent

        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let candidates = contents.filter { url in
            guard subtitleExtensions.contains(url.pathExtension.lowercased()) else { return false }
            let name = url.deletingPathExtension().lastPathComponent
            return name == base || name.hasPrefix(base + ".")
        }

        let preferred = Set(preferredLanguages.map { $0.lowercased() })
        return candidates
            .sorted { score($0, base: base, preferred: preferred) >
                      score($1, base: base, preferred: preferred) }
            .map(\.standardizedFileURL)
    }

    private static let formatRank: [String: Int] = ["srt": 100, "vtt": 80, "ass": 60, "ssa": 60, "sub": 40]

    private static func score(_ url: URL, base: String, preferred: Set<String>) -> Int {
        let name = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.lowercased()
        var s = formatRank[ext, default: 0]

        if name == base {
            s += 1000
        } else if name.hasPrefix(base + ".") {
            let tag = String(name.dropFirst(base.count + 1))
                .components(separatedBy: ".")
                .first?
                .lowercased() ?? ""
            s += preferred.contains(tag) ? 500 : 100
        }

        return s
    }
}
