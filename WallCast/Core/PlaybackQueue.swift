//  PlaybackQueue.swift
//  WallCast
//  MIT License

import Foundation

struct PlaybackQueueEntry: Identifiable, Equatable, Codable {
    enum MediaKind: Equatable, Codable {
        case video
        case audio
        case image
        case other

        init(mimeType: String) {
            if mimeType.hasPrefix("video") {
                self = .video
            } else if mimeType.hasPrefix("audio") {
                self = .audio
            } else if mimeType.hasPrefix("image") {
                self = .image
            } else {
                self = .other
            }
        }

        init(item: MediaItem) {
            if let protocolInfo = item.protocolInfo,
               let mimeType = Self.mimeType(fromProtocolInfo: protocolInfo) {
                self.init(mimeType: mimeType)
                return
            }
            if item.upnpClass.contains("video") {
                self = .video
            } else if item.upnpClass.contains("audio") || item.upnpClass.contains("music") {
                self = .audio
            } else if item.upnpClass.contains("image") || item.upnpClass.contains("photo") {
                self = .image
            } else {
                self = .other
            }
        }

        var systemImage: String {
            switch self {
            case .video: return "film"
            case .audio: return "music.note"
            case .image: return "photo"
            case .other: return "doc"
            }
        }

        private static func mimeType(fromProtocolInfo protocolInfo: String) -> String? {
            let parts = protocolInfo.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count >= 3, !parts[2].isEmpty else { return nil }
            return String(parts[2])
        }
    }

    enum Source: Equatable, Codable {
        case localFile(URL)
        case serverItem(MediaItem)
        case remoteURL(URL)
    }

    let id: UUID
    let title: String
    let systemImage: String
    let mediaKind: MediaKind
    let source: Source
    var loadedDuration: TimeInterval?   // populated asynchronously for local files via AVFoundation
    var loadedTitle: String?            // embedded metadata title (audio files); overrides filename

    init(id: UUID = UUID(), localFile fileURL: URL) {
        self.id = id
        let mime = LocalFileServer.mimeType(for: fileURL.pathExtension)
        title = fileURL.deletingPathExtension().lastPathComponent
        mediaKind = MediaKind(mimeType: mime)
        systemImage = mediaKind.systemImage
        source = .localFile(fileURL)
        loadedDuration = nil
        loadedTitle = nil
    }

    init(id: UUID = UUID(), serverItem item: MediaItem) {
        self.id = id
        title = item.title
        mediaKind = MediaKind(item: item)
        systemImage = mediaKind.systemImage
        source = .serverItem(item)
        loadedDuration = nil
        loadedTitle = nil
    }

    /// Preferred display title: embedded metadata title for local files, or the source title.
    var displayTitle: String { loadedTitle ?? title }

    /// Duration in seconds, if available. Returns AVFoundation-loaded value for local files,
    /// or the DLNA res@duration value for server items.
    var duration: TimeInterval? {
        if let loaded = loadedDuration, loaded > 0 { return loaded }
        guard case .serverItem(let item) = source, item.duration > 0 else { return nil }
        return item.duration
    }

    /// A direct media link or live stream the renderer pulls itself. Unknown or
    /// HLS/DASH extensions default to video, since this is for casting remote video.
    var mediaURL: URL? {
        switch source {
        case .localFile(let url): return url
        case .serverItem(let item): return item.resourceURL
        case .remoteURL(let url): return url
        }
    }

    init(id: UUID = UUID(), remoteURL url: URL, title overrideTitle: String? = nil) {
        self.id = id
        let mime = MediaResourceDescriptor.mimeType(forExtension: url.pathExtension)
        title = overrideTitle?.isEmpty == false ? overrideTitle! : MediaResourceDescriptor.title(forRemoteURL: url)
        if mime.hasPrefix("audio") {
            mediaKind = .audio
        } else if mime.hasPrefix("image") {
            mediaKind = .image
        } else {
            mediaKind = .video
        }
        systemImage = mediaKind.systemImage
        source = .remoteURL(url)
    }
}

struct PlaybackQueue: Equatable, Codable {
    private(set) var entries: [PlaybackQueueEntry] = []
    var isLooping = false

    var isEmpty: Bool { entries.isEmpty }
    var count: Int { entries.count }

    mutating func enqueue(_ entry: PlaybackQueueEntry) {
        entries.append(entry)
    }

    mutating func enqueue(contentsOf newEntries: [PlaybackQueueEntry]) {
        entries.append(contentsOf: newEntries)
    }

    mutating func remove(id: PlaybackQueueEntry.ID) {
        entries.removeAll { $0.id == id }
    }

    mutating func clear() {
        entries.removeAll()
    }

    mutating func replaceEntries(_ newEntries: [PlaybackQueueEntry]) {
        entries = newEntries
    }

    mutating func setDuration(_ duration: TimeInterval, for id: PlaybackQueueEntry.ID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].loadedDuration = duration
    }

    mutating func setTitle(_ title: String, for id: PlaybackQueueEntry.ID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].loadedTitle = title
    }

    mutating func move(from source: IndexSet, to destination: Int) {
        entries.move(fromOffsets: source, toOffset: destination)
    }

    mutating func shuffle() {
        entries.shuffle()
    }

    mutating func advance(after current: PlaybackQueueEntry?) -> PlaybackQueueEntry? {
        if isLooping, let current {
            entries.append(current)
        }

        if !entries.isEmpty {
            return entries.removeFirst()
        }

        return isLooping ? current : nil
    }
}
