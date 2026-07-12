//  WallMapperManifest.swift
//  WallCast
//  MIT License

import Foundation

struct WallMapperManifest: Equatable {
    struct Mask: Identifiable, Equatable {
        let rawPath: String
        let url: URL
        let isAvailable: Bool

        var id: String { "\(rawPath)|\(url.absoluteString)" }
    }

    struct Category: Identifiable, Equatable {
        let wallName: String
        let name: String
        let masks: [Mask]

        var id: String { "\(wallName)/\(name)" }
        var maskURLs: [URL] { masks.map(\.url) }
        var availableMaskURLs: [URL] {
            masks
                .filter { $0.isAvailable && $0.url.isFileURL }
                .map(\.url)
        }
        var maskCount: Int { masks.count }
        var availableMaskCount: Int { availableMaskURLs.count }
        var unavailableMaskCount: Int { masks.filter { !$0.isAvailable }.count }
        var hasAvailableMasks: Bool { !availableMaskURLs.isEmpty }

        var countLabel: String {
            guard maskCount > 0 else { return "No masks" }
            let base = "\(maskCount) mask" + (maskCount == 1 ? "" : "s")
            guard unavailableMaskCount > 0 else { return base }
            return "\(base), \(unavailableMaskCount) unavailable"
        }
    }

    struct Wall: Identifiable, Equatable {
        let name: String
        let categories: [Category]

        var id: String { name }
        var maskCount: Int { categories.reduce(0) { $0 + $1.maskCount } }
        var availableMaskCount: Int { categories.reduce(0) { $0 + $1.availableMaskCount } }
        var unavailableMaskCount: Int { categories.reduce(0) { $0 + $1.unavailableMaskCount } }
        var countLabel: String {
            "\(maskCount) mask" + (maskCount == 1 ? "" : "s")
        }
    }

    let sourceURL: URL?
    let walls: [Wall]

    var isEmpty: Bool { walls.isEmpty }
    var wallCount: Int { walls.count }
    var categoryCount: Int { walls.reduce(0) { $0 + $1.categories.count } }
    var maskCount: Int { walls.reduce(0) { $0 + $1.maskCount } }
    var availableMaskCount: Int { walls.reduce(0) { $0 + $1.availableMaskCount } }
    var unavailableMaskCount: Int { walls.reduce(0) { $0 + $1.unavailableMaskCount } }
    var displayName: String {
        sourceURL?.lastPathComponent ?? "WallMapper Manifest"
    }

    var summary: String {
        let wallText = "\(wallCount) wall" + (wallCount == 1 ? "" : "s")
        let maskText = "\(maskCount) mask" + (maskCount == 1 ? "" : "s")
        return "\(wallText), \(maskText)"
    }

    static func decode(
        data: Data,
        sourceURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws -> WallMapperManifest {
        let decoded = try JSONDecoder().decode([String: [String: [String]]].self, from: data)
        let baseURL = sourceURL?.deletingLastPathComponent()
        let walls = decoded
            .map { wallName, categories in
                Wall(
                    name: wallName,
                    categories: categories
                        .map { categoryName, maskPaths in
                            Category(
                                wallName: wallName,
                                name: categoryName,
                                masks: maskPaths
                                    .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                                    .map {
                                        let url = resolvedURL(for: $0, baseURL: baseURL)
                                        return Mask(
                                            rawPath: $0,
                                            url: url,
                                            isAvailable: isAvailable(url, fileManager: fileManager)
                                        )
                                    }
                            )
                        }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                )
            }
            .filter { !$0.categories.isEmpty }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        guard !walls.isEmpty else {
            throw WallMapperManifestError.empty
        }

        return WallMapperManifest(sourceURL: sourceURL, walls: walls)
    }

    func resolvingMasks(
        relativeTo folderURL: URL,
        fileManager: FileManager = .default
    ) -> WallMapperManifest {
        WallMapperManifest(
            sourceURL: sourceURL,
            walls: walls.map { wall in
                Wall(
                    name: wall.name,
                    categories: wall.categories.map { category in
                        Category(
                            wallName: category.wallName,
                            name: category.name,
                            masks: category.masks.map { mask in
                                guard !mask.isAvailable else { return mask }
                                let url = Self.resolvedURL(for: mask.rawPath, baseURL: folderURL)
                                return Mask(
                                    rawPath: mask.rawPath,
                                    url: url,
                                    isAvailable: Self.isAvailable(url, fileManager: fileManager)
                                )
                            }
                        )
                    }
                )
            }
        )
    }

    private static func resolvedURL(for path: String, baseURL: URL?) -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme != nil {
            return url
        }
        guard let baseURL, !trimmed.hasPrefix("/") else {
            return URL(fileURLWithPath: trimmed)
        }
        return baseURL.appendingPathComponent(trimmed)
    }

    private static func isAvailable(_ url: URL, fileManager: FileManager) -> Bool {
        guard url.isFileURL else { return false }
        return fileManager.fileExists(atPath: url.path)
    }
}

enum WallMapperManifestError: LocalizedError, Equatable {
    case empty
    case unreadable

    var errorDescription: String? {
        switch self {
        case .empty:
            return "This WallMapper manifest did not include any wall categories."
        case .unreadable:
            return "This file does not look like a WallMapper manifest."
        }
    }
}
