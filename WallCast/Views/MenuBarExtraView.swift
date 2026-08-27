//  MenuBarExtraView.swift
//  WallCast — system status menu for quick playback control.
//  MIT License

import SwiftUI

/// Content shown in the macOS menu bar extra (status menu icon).
struct MenuBarExtraView: View {
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject private var controller: CastController
    @State private var localVolume: Double = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            nowPlayingHeader
            Divider()
            transportControls
            Divider()
            volumeControls
            if !controller.visibleQueueEntries.isEmpty {
                Divider()
                queueSummary
            }
            Divider()
            Button("Open WallCast") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .keyboardShortcut("o", modifiers: [.command])
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var nowPlayingHeader: some View {
        if controller.nowCastingTitle.isEmpty {
            Text("Nothing Playing")
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.nowCastingTitle)
                    .font(.headline)
                    .lineLimit(2)
                if let renderer = controller.selectedRenderer {
                    Text(controller.displayName(for: renderer))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 4) {
            Button {
                controller.skipToPrevious()
            } label: {
                Image(systemName: "backward.fill")
            }
            .buttonStyle(.plain)
            .disabled(controller.nowCastingTitle.isEmpty)

            Button {
                if controller.playback.isPlaying { controller.pause() } else { controller.play() }
            } label: {
                Image(systemName: controller.playback.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 20)
            }
            .buttonStyle(.plain)
            .disabled(controller.nowCastingTitle.isEmpty)

            Button {
                controller.skipToNext()
            } label: {
                Image(systemName: "forward.fill")
            }
            .buttonStyle(.plain)
            .disabled(controller.nowCastingTitle.isEmpty)

            Spacer()

            Button {
                controller.stop()
            } label: {
                Image(systemName: "stop.fill")
            }
            .buttonStyle(.plain)
            .disabled(controller.nowCastingTitle.isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var volumeControls: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill")
                .foregroundStyle(.secondary)
                .imageScale(.small)
            Slider(
                value: $localVolume,
                in: 0...100,
                step: 1,
                onEditingChanged: { editing in
                    if !editing { controller.setVolume(Int(localVolume)) }
                }
            )
            .disabled(controller.nowCastingTitle.isEmpty)
            .onAppear { localVolume = Double(controller.playback.volume) }
            .onChange(of: controller.playback.volume) { _, vol in
                localVolume = Double(vol)
            }
            Image(systemName: "speaker.wave.3.fill")
                .foregroundStyle(.secondary)
                .imageScale(.small)
            Text("\(Int(localVolume))%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var queueSummary: some View {
        let entries = controller.visibleQueueEntries
        let next = entries.first
        VStack(alignment: .leading, spacing: 2) {
            Text("Up Next · \(entries.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let next {
                Text(next.title)
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
