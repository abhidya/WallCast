//  M3UPlaylist.swift
//  WallCast
//  MIT License
//
//  Parse an Extended M3U / IPTV playlist into a list of castable remote links —
//  the "import an M3U of channels" feature competitors (LocalCast, Web Video
//  Cast) ship. Pure and testable; the file/network I/O and the enqueue live on
//  Cast controller. A single HLS *media* playlist (segments, #EXT-X- tags) is
//  NOT a channel list — parse returns [] for it so the caller casts the URL
//  directly as a live stream, as before.

import Foundation

enum M3UPlaylist {
    struct Entry: Equatable, Codable {
        let title: String
        let url: URL
        /// From the `group-title="…"` attribute on the `#EXTINF` line; nil when absent.
        let groupTitle: String?

        init(title: String, url: URL, groupTitle: String? = nil) {
            self.title = title
            self.url = url
            self.groupTitle = groupTitle
        }
    }

    /// Parse Extended-M3U / IPTV text into channel entries. Returns [] when the
    /// text is not a multi-entry channel list (plain text, an HLS media playlist,
    /// or no usable http(s) URLs), letting the caller fall back to direct cast.
    static func parse(_ text: String) -> [Entry] {
        // An HLS media/variant playlist describes one stream's segments/renditions,
        // not a list of channels — leave it to the live-stream path.
        guard !text.contains("#EXT-X-") else { return [] }

        var entries: [Entry] = []
        var pendingTitle: String?
        var pendingGroup: String?

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            if line.hasPrefix("#EXTINF:") {
                pendingTitle = Self.title(fromExtInf: line)
                pendingGroup = Self.attribute("group-title", fromExtInf: line)
                continue
            }
            if line.hasPrefix("#") { continue }   // #EXTM3U and any other directive

            if let url = RemoteMediaURL.parse(line) {
                let title = pendingTitle?.isEmpty == false ? pendingTitle! : (url.host ?? "Channel")
                entries.append(Entry(title: title, url: url, groupTitle: pendingGroup))
            }
            pendingTitle = nil
            pendingGroup = nil
        }
        return entries
    }

    /// The channel name from an `#EXTINF:<duration> <attrs>,<Title>` line — the
    /// text after the last comma, with any attributes before it stripped.
    private static func title(fromExtInf line: String) -> String? {
        guard let commaIndex = line.lastIndex(of: ",") else { return nil }
        let title = line[line.index(after: commaIndex)...].trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }

    /// Extract a quoted attribute value like `group-title="Sports"` from an #EXTINF line.
    static func attribute(_ name: String, fromExtInf line: String) -> String? {
        let pattern = "\(name)=\""
        guard let start = line.range(of: pattern)?.upperBound else { return nil }
        guard let end = line[start...].firstIndex(of: "\"") else { return nil }
        let value = String(line[start..<end])
        return value.isEmpty ? nil : value
    }
}
