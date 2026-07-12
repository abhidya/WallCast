//  PlaylistBrowserView.swift
//  WallCast — IPTV / M3U channel browser with group-title sections.
//  MIT License

import SwiftUI

struct PlaylistBrowserView: View {
    let channels: [M3UPlaylist.Entry]
    let playlistName: String
    /// Source URL to enable "Save Playlist"; nil when the source was a local file.
    var sourceURL: URL? = nil
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var didSave = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(playlistName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text("\(channels.count) channels")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !didSave && !isAlreadySaved {
                    Button {
                        controller.savePlaylist(name: playlistName, sourceURL: sourceURL, channels: channels)
                        didSave = true
                    } label: {
                        Label("Save", systemImage: "bookmark")
                    }
                    .buttonStyle(.bordered)
                } else if didSave || isAlreadySaved {
                    Label("Saved", systemImage: "checkmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Menu {
                    Button("Enqueue All") {
                        let entries = filteredChannels.map {
                            PlaybackQueueEntry(remoteURL: $0.url, title: $0.title)
                        }
                        controller.enqueueItems(entries)
                    }
                    Button("Shuffle All into Up Next") {
                        let entries = filteredChannels.shuffled().map {
                            PlaybackQueueEntry(remoteURL: $0.url, title: $0.title)
                        }
                        controller.enqueueItems(entries)
                    }
                } label: {
                    Image(systemName: "text.line.last.and.arrowtriangle.forward")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(filteredChannels.isEmpty)
                .help("Add channels to Up Next")
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
            .padding([.horizontal, .top], 16)
            .padding(.bottom, 8)

            Divider()

            List {
                if filteredChannels.isEmpty {
                    Text("No channels match \"\(searchText)\"")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowSeparator(.hidden)
                } else if allChannelsUngrouped {
                    ForEach(filteredChannels) { channel in
                        ChannelRow(channel: channel)
                    }
                } else {
                    ForEach(sortedGroupKeys, id: \.self) { group in
                        Section(group) {
                            ForEach(grouped[group] ?? []) { channel in
                                ChannelRow(channel: channel)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, placement: .toolbar, prompt: "Filter channels")
        }
        .frame(minWidth: 420, minHeight: 500)
    }

    private var isAlreadySaved: Bool {
        controller.savedPlaylists.contains { $0.name == playlistName && $0.channels == channels }
    }

    // MARK: - Filtered & grouped

    private var filteredChannels: [M3UPlaylist.Entry] {
        guard !searchText.isEmpty else { return channels }
        let q = searchText.lowercased()
        return channels.filter {
            $0.title.lowercased().contains(q) ||
            ($0.groupTitle?.lowercased().contains(q) ?? false)
        }
    }

    private var allChannelsUngrouped: Bool {
        filteredChannels.allSatisfy { $0.groupTitle == nil }
    }

    private var grouped: [String: [M3UPlaylist.Entry]] {
        Dictionary(grouping: filteredChannels) { $0.groupTitle ?? "Other" }
    }

    private var sortedGroupKeys: [String] {
        grouped.keys.sorted { a, b in
            if a == "Other" { return false }
            if b == "Other" { return true }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }
}

// MARK: - ChannelRow

private struct ChannelRow: View {
    let channel: M3UPlaylist.Entry
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isHovering ? "play.fill" : "dot.radiowaves.left.and.right")
                .font(.body)
                .foregroundStyle(isHovering ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 22)
                .animation(.easeInOut(duration: 0.12), value: isHovering)
            Text(channel.title)
                .lineLimit(1)
            Spacer()
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture {
            controller.castRemoteLink(channel.url.absoluteString)
            dismiss()
        }
        .contextMenu {
            Button("Play Now") {
                controller.castRemoteLink(channel.url.absoluteString)
                dismiss()
            }
            Button("Add to Up Next") {
                controller.enqueueItems([PlaybackQueueEntry(remoteURL: channel.url, title: channel.title)])
            }
        }
    }
}

// MARK: - Entry identity for ForEach

extension M3UPlaylist.Entry: Identifiable {
    public var id: String { url.absoluteString }
}
