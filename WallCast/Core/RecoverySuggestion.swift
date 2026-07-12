//  RecoverySuggestion.swift
//  WallCast
//  MIT License

import Foundation

struct ManualAddCopy {
    static let title = "Add TV Manually"
    static let placeholder = "TV IP address, like 192.168.1.50"
    static let message = "Enter the TV or projector IP address. Advanced users can paste a setup URL."
    static let failureMessage = "WallCast could not find a TV, projector, or media library at this address. Check the IP address, or paste the setup URL from device settings."

    static func failureMessage(for address: String) -> String {
        "WallCast could not find a TV, projector, or media library at \(address). Check the IP address, or paste the setup URL from device settings."
    }
}

struct SubtitleCopy {
    static let useBestMatch = "Use Best Match"
    static let chooseSubtitleFile = "Choose Subtitle File"
    static let searchFromVideoName = "Search from video name"
    static let includeHearingImpaired = "Include hearing-impaired subtitles"
    static let includeMachineTranslated = "Include machine-translated subtitles"
}

struct RecoverySuggestion: Equatable {
    enum Context: Equatable {
        case global
        case serverBrowse
        case subtitleSearch
        case subtitleLoad
    }

    enum Action: Equatable, Hashable {
        case searchAgain
        case addByIP
        case openDiagnostics
        case openSubtitleSettings
        case loadLocalSubtitle
        case retry
        case resumePlayback
    }

    let title: String
    let message: String
    let actionTitle: String?
    let action: Action?
    let secondaryActionTitle: String?
    let secondaryAction: Action?

    init(
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: Action? = nil,
        secondaryActionTitle: String? = nil,
        secondaryAction: Action? = nil
    ) {
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
        self.secondaryActionTitle = secondaryActionTitle
        self.secondaryAction = secondaryAction
    }

    static func make(from rawMessage: String, context: Context) -> RecoverySuggestion {
        let message = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = message.lowercased()

        switch context {
        case .serverBrowse:
            return serverBrowseSuggestion
        case .subtitleSearch:
            return subtitleSearchSuggestion(normalized: normalized)
        case .subtitleLoad:
            return subtitleLoadSuggestion(normalized: normalized)
        case .global:
            return globalSuggestion(normalized: normalized, original: message)
        }
    }

    private static var serverBrowseSuggestion: RecoverySuggestion {
        RecoverySuggestion(
            title: "Could not open this media library",
            message: "This media library did not return folders. Try again, or copy Diagnostics if it keeps happening.",
            actionTitle: "Try Again",
            action: .retry
        )
    }

    private static func subtitleSearchSuggestion(normalized: String) -> RecoverySuggestion {
        if normalized.contains("api key") {
            return RecoverySuggestion(
                title: "Could not load subtitles",
                message: "Add your own OpenSubtitles API key once. Local subtitle files still work without it.",
                actionTitle: "Open Settings",
                action: .openSubtitleSettings,
                secondaryActionTitle: SubtitleCopy.chooseSubtitleFile,
                secondaryAction: .loadLocalSubtitle
            )
        }
        if normalized.contains("filename") || normalized.contains("query") {
            return RecoverySuggestion(
                title: "Choose a video first",
                message: "WallCast searches subtitles from the video filename.",
                actionTitle: SubtitleCopy.chooseSubtitleFile,
                action: .loadLocalSubtitle
            )
        }
        return RecoverySuggestion(
            title: "Could not load subtitles",
            message: "OpenSubtitles did not return results right now. Try again, or load an SRT/VTT file from this device.",
            actionTitle: "Try Again",
            action: .retry,
            secondaryActionTitle: SubtitleCopy.chooseSubtitleFile,
            secondaryAction: .loadLocalSubtitle
        )
    }

    private static func subtitleLoadSuggestion(normalized: String) -> RecoverySuggestion {
        if normalized.contains("username") ||
            normalized.contains("password") ||
            normalized.contains("credentials") ||
            normalized.contains("401") {
            return RecoverySuggestion(
                title: "Subtitle download needs login",
                message: "Enter your OpenSubtitles username and password. WallCast saves the password in Keychain.",
                actionTitle: "Open Settings",
                action: .openSubtitleSettings,
                secondaryActionTitle: SubtitleCopy.chooseSubtitleFile,
                secondaryAction: .loadLocalSubtitle
            )
        }
        if normalized.contains("cast a video") {
            return RecoverySuggestion(
                title: "Start a video first",
                message: "Subtitles can be loaded after a video is casting.",
                actionTitle: SubtitleCopy.chooseSubtitleFile,
                action: .loadLocalSubtitle
            )
        }
        return RecoverySuggestion(
            title: "Subtitle could not load",
            message: "Try another result, or load a local SRT/VTT file. Some TVs ignore external subtitles.",
            actionTitle: SubtitleCopy.chooseSubtitleFile,
            action: .loadLocalSubtitle
        )
    }

    private static func globalSuggestion(normalized: String, original: String) -> RecoverySuggestion {
        if normalized.contains("connection to") &&
            (normalized.contains("interrupted") || normalized.contains("lost")) {
            return RecoverySuggestion(
                title: "Connection interrupted",
                message: "Reconnect to the TV and resume near the last known position.",
                actionTitle: "Reconnect",
                action: .resumePlayback,
                secondaryActionTitle: "Diagnostics",
                secondaryAction: .openDiagnostics
            )
        }
        if normalized.contains("add a tv or projector") ||
            normalized.contains("no tv or projector") ||
            normalized.contains("add a tv") {
            return RecoverySuggestion(
                title: "No TV or projector yet",
                message: "WallCast hasn't found a screen on your Wi-Fi. It looks for DLNA/UPnP TVs, projectors, and Chromecasts. Check this Mac and the TV are on the same network, then search again — or add a DLNA device by IP address.",
                actionTitle: "Search Again",
                action: .searchAgain,
                secondaryActionTitle: ManualAddCopy.title,
                secondaryAction: .addByIP
            )
        }
        if normalized.contains("network discovery") ||
            normalized.contains("could not start") ||
            normalized.contains("permission") {
            return RecoverySuggestion(
                title: "No devices found",
                message: "Make sure your TV or projector is on and connected to the same Wi-Fi as this device.",
                actionTitle: "Search Again",
                action: .searchAgain,
                secondaryActionTitle: ManualAddCopy.title,
                secondaryAction: .addByIP
            )
        }
        if normalized.contains("no upnp device description") ||
            normalized.contains("device description") ||
            normalized.contains("setup url") ||
            normalized.contains("add by ip") {
            return RecoverySuggestion(
                title: "Could not add device",
                message: ManualAddCopy.failureMessage,
                actionTitle: ManualAddCopy.title,
                action: .addByIP,
                secondaryActionTitle: "Search Again",
                secondaryAction: .searchAgain
            )
        }
        if normalized.contains("no playable resource url") ||
            normalized.contains("no playable media") {
            return RecoverySuggestion(
                title: "This item cannot be played",
                message: "The media library did not provide a playable media link. Choose a different item.",
                actionTitle: "Diagnostics",
                action: .openDiagnostics
            )
        }
        if normalized.contains("rejected the command") ||
            normalized.contains("unexpected response") ||
            normalized.contains("avtransport") ||
            normalized.contains("soap") {
            return RecoverySuggestion(
                title: "Could not reach the TV",
                message: "The device did not accept the command. Make sure it is awake and on the same Wi-Fi, then try again.",
                actionTitle: "Diagnostics",
                action: .openDiagnostics
            )
        }
        if normalized.contains("local file server") ||
            normalized.contains("not running") {
            return RecoverySuggestion(
                title: "Could not serve this file",
                message: "Stop casting and choose the file again. Keep WallCast open on the same Wi-Fi.",
                actionTitle: "Diagnostics",
                action: .openDiagnostics
            )
        }
        // Unrecognized error: show the raw message rather than hiding it — a
        // specific sentence beats a vague "try again" every time.
        return RecoverySuggestion(
            title: "Something needs attention",
            message: original.isEmpty
                ? "Try again. If this keeps happening, open Diagnostics and copy the report."
                : "\(original) If this keeps happening, open Diagnostics and copy the report.",
            actionTitle: "Diagnostics",
            action: .openDiagnostics
        )
    }
}
