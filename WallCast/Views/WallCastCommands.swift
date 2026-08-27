//  WallCastCommands.swift
//  WallCast
//  MIT License

import AppKit
import SwiftUI

/// Menu-bar commands for WallCast.
/// Registered via .commands { WallCastCommands(controller: controller) } in WallCastApp.
/// Uses @ObservedObject so the Mute label stays in sync without @FocusedObject.
struct WallCastCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var controller: CastController

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Cast a Link...") { controller.castLinkPromptRequested = true }
                .keyboardShortcut("l")
            Button("Rescan for Devices") { controller.refresh() }
                .keyboardShortcut("r")
        }

        CommandGroup(after: .windowArrangement) {
            Button("Show WallCast") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .keyboardShortcut("0")
        }

        CommandGroup(after: .help) {
            Button("Open Review Demo") {
                openWindow(id: "review-demo")
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        CommandMenu("Playback") {
            Button("Play / Pause") {
                if controller.playback.isPlaying { controller.pause() } else { controller.play() }
            }
            .keyboardShortcut(.space, modifiers: [])

            Button("Stop") { controller.stop() }
                .keyboardShortcut(".", modifiers: .command)

            Divider()

            Button("Skip to Previous") { controller.skipToPrevious() }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .shift])

            Button("Skip to Next") { controller.skipToNext() }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .shift])

            Divider()

            Button("Seek Back") {
                let raw = UserDefaults.standard.integer(forKey: "seekStep")
                let step = TimeInterval(raw > 0 ? raw : 15)
                controller.seek(to: max(0, controller.playback.position - step))
            }
            .keyboardShortcut(.leftArrow, modifiers: .command)

            Button("Seek Forward") {
                let raw = UserDefaults.standard.integer(forKey: "seekStep")
                let step = TimeInterval(raw > 0 ? raw : 15)
                controller.seek(to: controller.playback.position + step)
            }
            .keyboardShortcut(.rightArrow, modifiers: .command)

            Divider()

            Button("Volume Up") {
                controller.setVolume(min(100, controller.playback.volume + 5))
            }
            .keyboardShortcut(.upArrow, modifiers: .command)

            Button("Volume Down") {
                controller.setVolume(max(0, controller.playback.volume - 5))
            }
            .keyboardShortcut(.downArrow, modifiers: .command)

            Button(controller.playback.muted ? "Unmute" : "Mute") {
                controller.toggleMute()
            }
            .keyboardShortcut("m", modifiers: [.command, .option])

            Divider()

            Button("Subtitle Later (+0.5 s)") {
                guard controller.subtitle.loadedName != nil else { return }
                controller.subtitleOffset += 0.5
                controller.reapplySubtitleWithCurrentOffset()
            }
            .keyboardShortcut("]", modifiers: [.command, .option])

            Button("Subtitle Earlier (−0.5 s)") {
                guard controller.subtitle.loadedName != nil else { return }
                controller.subtitleOffset -= 0.5
                controller.reapplySubtitleWithCurrentOffset()
            }
            .keyboardShortcut("[", modifiers: [.command, .option])
        }
    }
}
