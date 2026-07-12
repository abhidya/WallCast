//  WallCastIntents.swift
//  WallCast — free & open-source DLNA/UPnP caster for iOS and macOS.
//  No ads. No subscriptions. No tracking. MIT License.

import AppIntents
import Foundation

// MARK: - Bridge

/// Lets AppIntents reach the live CastController without an extension process.
/// Set once from WallCastApp.init; cleared automatically when the controller deinits.
final class CastIntentBridge {
    static let shared = CastIntentBridge()
    private init() {}

    @MainActor weak var controller: CastController?
}

// MARK: - Intents

/// Cast a media URL immediately to the currently selected renderer.
struct CastURLIntent: AppIntent {
    static let title: LocalizedStringResource = "Cast URL with WallCast"
    static let description = IntentDescription(
        "Cast a direct video, audio, or live-stream URL to the TV or projector currently selected in WallCast."
    )
    static let openAppWhenRun = false

    @Parameter(title: "URL", description: "A direct link to a video, audio, or image file, or an HLS (.m3u8) stream URL.")
    var url: URL

    func perform() async throws -> some IntentResult {
        guard let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let schemeURL = URL(string: "wallcast://cast?url=\(encoded)") else {
            throw WallCastIntentError.badURL
        }
        await MainActor.run {
            CastIntentBridge.shared.controller?.handleURLScheme(schemeURL)
        }
        return .result()
    }
}

/// Add a media URL to the Up Next queue without casting immediately.
struct EnqueueURLIntent: AppIntent {
    static let title: LocalizedStringResource = "Enqueue URL in WallCast"
    static let description = IntentDescription(
        "Add a direct video, audio, or live-stream URL to the WallCast Up Next queue without interrupting what is already playing."
    )
    static let openAppWhenRun = false

    @Parameter(title: "URL", description: "A direct link to a video, audio, or image file, or an HLS (.m3u8) stream URL.")
    var url: URL

    func perform() async throws -> some IntentResult {
        guard let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let schemeURL = URL(string: "wallcast://enqueue?url=\(encoded)") else {
            throw WallCastIntentError.badURL
        }
        await MainActor.run {
            CastIntentBridge.shared.controller?.handleURLScheme(schemeURL)
        }
        return .result()
    }
}

/// Stop the current cast session.
struct StopCastingIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Casting"
    static let description = IntentDescription("Stop the current WallCast session and clear the now-playing state.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            CastIntentBridge.shared.controller?.stop()
        }
        return .result()
    }
}

// MARK: - Suggested shortcuts

struct WallCastShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CastURLIntent(),
            phrases: ["Cast a URL with \(.applicationName)"],
            shortTitle: "Cast URL",
            systemImageName: "play.rectangle.on.rectangle"
        )
        AppShortcut(
            intent: EnqueueURLIntent(),
            phrases: ["Enqueue a URL in \(.applicationName)"],
            shortTitle: "Enqueue URL",
            systemImageName: "plus.rectangle.on.rectangle"
        )
        AppShortcut(
            intent: StopCastingIntent(),
            phrases: ["Stop \(.applicationName)"],
            shortTitle: "Stop Casting",
            systemImageName: "stop.fill"
        )
    }
}

// MARK: - Errors

enum WallCastIntentError: Error, CustomLocalizedStringResourceConvertible {
    case badURL

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .badURL:
            return "The URL could not be encoded. Make sure it is a valid media URL."
        }
    }
}
