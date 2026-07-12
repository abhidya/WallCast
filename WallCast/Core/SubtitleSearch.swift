//  SubtitleSearch.swift
//  WallCast
//  MIT License
//
//  The pure "search brain" for subtitles (see CONTEXT.md → "Subtitle search").
//  It turns a media filename into a clean query, decides whether auto-search
//  should run, and ranks results — with no networking. The OpenSubtitles client
//  is the network shell; it hands raw results here for ranking. Keeping this
//  module pure makes its interface the test surface.

import Foundation

enum SubtitleSearch {
    /// Clean a media file's name into an OpenSubtitles query.
    static func query(for fileURL: URL) -> String {
        Filename.query(for: fileURL)
    }

    /// Clean a bare filename into a query (no path-extension assumptions).
    static func query(fromFilename filename: String) -> String {
        Filename.query(fromFilename: filename)
    }

    /// The query to auto-search for a file, or nil when auto-search should not
    /// run (disabled in settings, or the file is not a video).
    static func automaticQuery(for fileURL: URL, settings: OpenSubtitlesSettings) -> String? {
        Policy.automaticQuery(for: fileURL, settings: settings)
    }

    /// Rank raw subtitle hits against the query, best first.
    static func ranked(_ subtitles: [OpenSubtitlesSubtitle], query: String) -> [OpenSubtitlesSubtitle] {
        Ranker.ranked(subtitles, query: query)
    }
}

// MARK: - Implementation (hidden behind the SubtitleSearch interface)

private enum Filename {
    private static let technicalTokens: Set<String> = [
        "480p", "576p", "720p", "1080p", "1440p", "2160p", "4k",
        "8bit", "10bit", "aac", "ac3", "amzn", "atmos", "bluray",
        "brrip", "ddp", "ddp5", "ddp51", "dsnp", "dts", "dv", "dvd",
        "dvdrip", "hdr", "hdrip", "hdtv", "hevc", "hulu", "nf",
        "proper", "repack", "remux", "uhd", "web", "webdl", "webrip",
        "x264", "x265", "xvid", "yify", "yts"
    ]

    static func query(for fileURL: URL) -> String {
        query(fromFilename: fileURL.deletingPathExtension().lastPathComponent)
    }

    static func query(fromFilename filename: String) -> String {
        let normalizedFilename = stripSceneReleaseNoise(from: filename)
        let separators = CharacterSet(charactersIn: "._-+[]()")
        let rawTokens = normalizedFilename
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var kept: [String] = []
        for token in rawTokens {
            let lower = token.lowercased()
            if technicalTokens.contains(lower) || isCodecToken(lower) {
                break
            }
            kept.append(token)
        }

        return (kept.isEmpty ? rawTokens : kept).joined(separator: " ")
    }

    private static func stripSceneReleaseNoise(from filename: String) -> String {
        var cleaned = filename.trimmingCharacters(in: .whitespacesAndNewlines)

        while let tagRange = cleaned.range(
            of: #"^\[[^\]]{4,32}\]\s*"#,
            options: .regularExpression
        ) {
            cleaned.removeSubrange(tagRange)
        }

        guard let hyphen = cleaned.lastIndex(of: "-") else { return cleaned }
        let suffixStart = cleaned.index(after: hyphen)
        let suffix = String(cleaned[suffixStart...])
        let looksLikeReleaseGroup = suffix.range(
            of: #"^[A-Z0-9._]{2,20}$"#,
            options: .regularExpression
        ) != nil && suffix.range(of: #"[A-Z]"#, options: .regularExpression) != nil

        return looksLikeReleaseGroup ? String(cleaned[..<hyphen]) : cleaned
    }

    private static func isCodecToken(_ token: String) -> Bool {
        token.range(of: #"^\d{3,4}p$"#, options: .regularExpression) != nil ||
            token.range(of: #"^x?26[45]$"#, options: .regularExpression) != nil
    }
}

private enum Policy {
    static func automaticQuery(for fileURL: URL, settings: OpenSubtitlesSettings) -> String? {
        guard settings.autoSearchFilenames else { return nil }
        let mimeType = LocalFileServer.mimeType(for: fileURL.pathExtension)
        guard mimeType.hasPrefix("video") else { return nil }
        let query = Filename.query(for: fileURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? nil : query
    }
}

private enum Ranker {
    static func ranked(_ subtitles: [OpenSubtitlesSubtitle], query: String) -> [OpenSubtitlesSubtitle] {
        let queryTokens = Set(
            query
                .lowercased()
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { $0.count > 1 }
        )

        return subtitles
            .map { subtitle in
                var score = subtitle.score
                if subtitle.moviehashMatch { score += 1_000 }
                if subtitle.fromTrusted { score += 120 }
                if subtitle.hd { score += 30 }
                if subtitle.hearingImpaired { score += 10 }
                if subtitle.aiTranslated { score -= 15 }
                if subtitle.machineTranslated { score -= 100 }
                score += min(subtitle.downloadCount / 25, 200)
                score += Int(subtitle.ratings.rounded() * 10)
                score += subtitle.points

                let resultTokens = Set(
                    [subtitle.fileName, subtitle.release]
                        .joined(separator: " ")
                        .lowercased()
                        .split { !$0.isLetter && !$0.isNumber }
                        .map(String.init)
                )
                score += queryTokens.intersection(resultTokens).count * 25

                return OpenSubtitlesSubtitle(
                    subtitleID: subtitle.subtitleID,
                    language: subtitle.language,
                    fileID: subtitle.fileID,
                    fileName: subtitle.fileName,
                    release: subtitle.release,
                    downloadCount: subtitle.downloadCount,
                    ratings: subtitle.ratings,
                    points: subtitle.points,
                    fromTrusted: subtitle.fromTrusted,
                    hd: subtitle.hd,
                    hearingImpaired: subtitle.hearingImpaired,
                    aiTranslated: subtitle.aiTranslated,
                    machineTranslated: subtitle.machineTranslated,
                    moviehashMatch: subtitle.moviehashMatch,
                    webpageURL: subtitle.webpageURL,
                    score: score
                )
            }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                if $0.downloadCount != $1.downloadCount { return $0.downloadCount > $1.downloadCount }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
    }
}
