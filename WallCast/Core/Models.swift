//  Models.swift
//  WallCast — free & open-source DLNA/UPnP caster
//  MIT License

import Foundation

/// A UPnP service advertised by a device (e.g. AVTransport, ContentDirectory).
struct UPnPService: Hashable, Codable {
    let serviceType: String   // e.g. "urn:schemas-upnp-org:service:AVTransport:1"
    let controlURL: URL
}

/// A discovered DLNA/UPnP device.
struct DLNADevice: Identifiable, Hashable, Codable {
    enum Kind: String {
        case renderer = "Renderer"   // can play media (TV, projector, speaker)
        case server = "Server"       // hosts media (NAS, PC)
        case other = "Other"
    }

    let id: String                   // UDN, falls back to location URL
    let friendlyName: String
    let manufacturer: String
    let modelName: String
    let deviceType: String
    let location: URL                // device description URL
    let services: [UPnPService]
    var manuallyAdded: Bool = false

    var kind: Kind {
        if deviceType.contains("MediaRenderer") { return .renderer }
        if deviceType.contains("MediaServer") { return .server }
        if service(matching: "AVTransport") != nil { return .renderer }
        if service(matching: "ContentDirectory") != nil { return .server }
        return .other
    }

    func service(matching fragment: String) -> UPnPService? {
        services.first { $0.serviceType.contains(fragment) }
    }
}

/// Pure selection state for "choose a renderer" UI.
///
/// Keeps repeat casts fast without making SwiftUI views own sorting or fallback rules.
struct RendererSelection: Equatable {
    let renderers: [DLNADevice]
    let preferredRendererID: String?

    var hasRenderers: Bool { !renderers.isEmpty }

    var automaticQuickCastRenderer: DLNADevice? {
        renderers.count == 1 ? renderers[0] : nil
    }

    var preferredRenderer: DLNADevice? {
        guard let preferredRendererID else { return nil }
        return renderers.first { $0.id == preferredRendererID }
    }

    var sortedRenderers: [DLNADevice] {
        guard let preferredRenderer else { return renderers }
        return [preferredRenderer] + renderers.filter { $0.id != preferredRenderer.id }
    }
}

/// Routes a ready-to-cast source to either an immediate renderer or the shared picker.
///
/// This keeps file-picker, WallMapper, and UI-test fixture entry points on one
/// source-to-renderer decision module.
struct CastSourceRouting: Equatable {
    enum Decision: Equatable {
        case castNow(DLNADevice)
        case chooseRenderer
    }

    let rendererSelection: RendererSelection

    func decision(for fileURLs: [URL]) -> Decision? {
        guard !fileURLs.isEmpty else { return nil }
        if let renderer = rendererSelection.automaticQuickCastRenderer {
            return .castNow(renderer)
        }
        return .chooseRenderer
    }
}

/// An item or container returned by a ContentDirectory Browse call.
struct MediaItem: Identifiable, Hashable, Codable {
    let id: String                   // UPnP object id
    let parentID: String
    let title: String
    let isContainer: Bool
    let resourceURL: URL?
    let protocolInfo: String?
    let upnpClass: String            // e.g. object.item.videoItem
    var duration: TimeInterval = 0  // from res@duration attribute; 0 if absent
    var artworkURL: URL? = nil       // from upnp:albumArtURI; nil if absent

    var systemImage: String {
        if isContainer { return "folder" }
        if upnpClass.contains("video") { return "film" }
        if upnpClass.contains("audio") || upnpClass.contains("music") { return "music.note" }
        if upnpClass.contains("image") || upnpClass.contains("photo") { return "photo" }
        return "doc"
    }
}

/// Playback state reported by an AVTransport renderer.
struct PlaybackState: Equatable {
    var transportState: String = "STOPPED"   // PLAYING / PAUSED_PLAYBACK / STOPPED / TRANSITIONING
    var trackURI: String = ""
    var trackTitle: String = ""
    var position: TimeInterval = 0
    var duration: TimeInterval = 0
    var volume: Int = 50
    var muted: Bool = false

    var isPlaying: Bool { transportState == "PLAYING" }
}

enum WallCastError: LocalizedError {
    case noAVTransport
    case noContentDirectory
    case badResponse(String)
    case soapFault(String)
    case serverNotRunning

    var errorDescription: String? {
        switch self {
        case .noAVTransport: return "This device does not expose an AVTransport service (it can't be cast to)."
        case .noContentDirectory: return "This device does not expose a ContentDirectory service (it can't be browsed)."
        case .badResponse(let s): return "Unexpected response from device: \(s)"
        case .soapFault(let s): return "Device rejected the command: \(s)"
        case .serverNotRunning: return "Local file server is not running."
        }
    }
}

/// UPnP time format helpers ("H:MM:SS").
enum UPnPTime {
    static func parse(_ s: String) -> TimeInterval {
        let parts = s.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 3 else { return 0 }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    /// Lenient parser for user-typed timestamps: accepts "SS", "MM:SS", or "H:MM:SS".
    static func parseInput(_ s: String) -> TimeInterval? {
        let parts = s.trimmingCharacters(in: .whitespaces)
            .split(separator: ":").compactMap { Double($0) }
        switch parts.count {
        case 1: return parts[0]
        case 2: return parts[0] * 60 + parts[1]
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        default: return nil
        }
    }

    static func format(_ t: TimeInterval) -> String {
        let total = Int(t.rounded())
        return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }
}
