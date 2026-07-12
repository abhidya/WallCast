//  MediaResourceDescriptor.swift
//  WallCast
//  MIT License

import Foundation

struct MediaResourceDescriptor: Equatable {
    struct Subtitle: Equatable {
        let uri: String
        let fileName: String
        let format: String
        let mimeType: String
        let protocolInfo: String

        init(localFile fileURL: URL, servedURL: URL) {
            let format = Self.format(forExtension: fileURL.pathExtension)
            let mimeType = Self.mimeType(forFormat: format)
            self.uri = servedURL.absoluteString
            self.fileName = fileURL.lastPathComponent
            self.format = format
            self.mimeType = mimeType
            self.protocolInfo = "http-get:*:\(mimeType):*"
        }

        static func format(forExtension ext: String) -> String {
            switch ext.lowercased() {
            case "vtt": return "vtt"
            default: return "srt"
            }
        }

        static func mimeType(forFormat format: String) -> String {
            switch format.lowercased() {
            case "vtt": return "text/vtt"
            default: return "text/srt"
            }
        }
    }

    let uri: String
    let title: String
    let mimeType: String
    let upnpClass: String
    let protocolInfo: String
    let dlnaContentFeatures: String
    var subtitle: Subtitle?

    init(localFile fileURL: URL, servedURL: URL) {
        let mime = Self.mimeType(forExtension: fileURL.pathExtension)
        self.init(
            uri: servedURL.absoluteString,
            title: fileURL.lastPathComponent,
            mimeType: mime,
            upnpClass: Self.upnpClass(forMime: mime),
            protocolInfo: Self.protocolInfo(forMime: mime),
            dlnaContentFeatures: Self.dlnaContentFeatures
        )
    }

    /// A media item the renderer pulls straight from a remote URL — a direct
    /// link (.mp4/.mkv) or a live stream (.m3u8 HLS). No local file server.
    init(remoteURL url: URL, title overrideTitle: String? = nil) {
        let mime = Self.mimeType(forExtension: url.pathExtension)
        self.init(
            uri: url.absoluteString,
            title: overrideTitle ?? Self.title(forRemoteURL: url),
            mimeType: mime,
            upnpClass: Self.upnpClass(forMime: mime),
            protocolInfo: Self.protocolInfo(forMime: mime),
            dlnaContentFeatures: Self.dlnaContentFeatures
        )
    }

    init(serverItem item: MediaItem) throws {
        guard let resourceURL = item.resourceURL else {
            throw WallCastError.badResponse("This item has no playable resource URL.")
        }
        let protocolInfo = item.protocolInfo ?? Self.protocolInfo(forMime: "video/mp4")
        self.init(
            uri: resourceURL.absoluteString,
            title: item.title,
            mimeType: Self.mimeType(fromProtocolInfo: protocolInfo) ?? "video/mp4",
            upnpClass: item.upnpClass.isEmpty ? "object.item.videoItem" : item.upnpClass,
            protocolInfo: protocolInfo,
            dlnaContentFeatures: Self.dlnaContentFeatures
        )
    }

    init(
        uri: String,
        title: String,
        mimeType: String,
        upnpClass: String,
        protocolInfo: String,
        dlnaContentFeatures: String,
        subtitle: Subtitle? = nil
    ) {
        self.uri = uri
        self.title = title
        self.mimeType = mimeType
        self.upnpClass = upnpClass
        self.protocolInfo = protocolInfo
        self.dlnaContentFeatures = dlnaContentFeatures
        self.subtitle = subtitle
    }

    /// A readable title for a remote link: the filename, else the host.
    static func title(forRemoteURL url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        if !name.isEmpty, name != "/" { return name }
        return url.host ?? url.absoluteString
    }

    static let dlnaContentFeatures = "DLNA.ORG_OP=01;DLNA.ORG_CI=0"

    static func protocolInfo(forMime mime: String) -> String {
        "http-get:*:\(mime):\(dlnaContentFeatures)"
    }

    static func upnpClass(forMime mime: String) -> String {
        if mime.hasPrefix("audio") { return "object.item.audioItem.musicTrack" }
        if mime.hasPrefix("image") { return "object.item.imageItem.photo" }
        return "object.item.videoItem"
    }

    static func mimeType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "mkv": return "video/x-matroska"
        case "avi": return "video/x-msvideo"
        case "webm": return "video/webm"
        case "m3u8": return "application/vnd.apple.mpegurl"
        case "ts": return "video/mp2t"
        case "mpd": return "application/dash+xml"
        case "mp3": return "audio/mpeg"
        case "m4a", "aac": return "audio/mp4"
        case "flac": return "audio/flac"
        case "wav": return "audio/wav"
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "heic": return "image/heic"
        case "srt": return "text/srt"
        case "vtt": return "text/vtt"
        default: return "application/octet-stream"
        }
    }

    private static func mimeType(fromProtocolInfo protocolInfo: String) -> String? {
        let parts = protocolInfo.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 3, !parts[2].isEmpty else { return nil }
        return String(parts[2])
    }
}
