//  RemoteMedia.swift
//  WallCast
//  MIT License
//
//  Validate a pasted link before it becomes a cast source. Only http(s) URLs
//  with a host are accepted — the renderer has to be able to pull the bytes, so
//  file://, ftp, app deep links, and junk are rejected. Pure and testable.

import Foundation

enum RemoteMediaURL {
    static func parse(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }
}
