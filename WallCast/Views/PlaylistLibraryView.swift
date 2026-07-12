//  PlaylistLibraryView.swift
//  WallCast — saved IPTV / M3U playlist library.
//  MIT License

import SwiftUI

struct PlaylistLibraryView: View {
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss
    @State private var showAddByURL = false
    @State private var addURLText = ""
    @State private var addNameText = ""
    @State private var addError: String?
    @State private var isAdding = false
    @State private var playlistToBrowse: SavedPlaylist?
    @State private var refreshingID: UUID?
    @State private var refreshError: String?
    @State private var searchText = ""
    @State private var playlistIDToDelete: UUID?

    private var filteredPlaylists: [SavedPlaylist] {
        guard !searchText.isEmpty else { return controller.savedPlaylists }
        return controller.savedPlaylists.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Saved Playlists")
                    .font(.headline)
                Spacer()
                Button { showAddByURL = true } label: {
                    Image(systemName: "plus")
                }
                .help("Add playlist by URL")
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
            .padding([.horizontal, .top], 16)
            .padding(.bottom, 8)

            Divider()

            if controller.savedPlaylists.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No saved playlists yet.")
                        .foregroundStyle(.secondary)
                    Button("Add Playlist by URL") { showAddByURL = true }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                List {
                    if filteredPlaylists.isEmpty {
                        Text("No playlists match \"\(searchText)\"")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(filteredPlaylists) { playlist in
                            PlaylistRowView(
                                playlist: playlist,
                                isRefreshing: refreshingID == playlist.id,
                                onBrowse: { playlistToBrowse = playlist },
                                onRefresh: { refresh(playlist) },
                                onDelete: { playlistIDToDelete = playlist.id }
                            )
                        }
                        .onMove(perform: searchText.isEmpty ? { controller.movePlaylists(from: $0, to: $1) } : nil)
                    }
                }
                .searchable(text: $searchText, placement: .toolbar, prompt: "Search playlists")
            }
        }
        .frame(minWidth: 380, minHeight: 400)
        .sheet(isPresented: $showAddByURL) {
            AddPlaylistByURLView(
                urlText: $addURLText,
                nameText: $addNameText,
                error: $addError,
                isAdding: $isAdding,
                onAdd: addByURL,
                onCancel: {
                    showAddByURL = false
                    addURLText = ""
                    addNameText = ""
                    addError = nil
                }
            )
            .environmentObject(controller)
        }
        .sheet(item: $playlistToBrowse) { playlist in
            PlaylistBrowserView(channels: playlist.channels, playlistName: playlist.name)
                .environmentObject(controller)
        }
        .alert("Could not refresh playlist", isPresented: Binding(
            get: { refreshError != nil },
            set: { if !$0 { refreshError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(refreshError ?? "")
        }
        .confirmationDialog("Delete this playlist?", isPresented: Binding(
            get: { playlistIDToDelete != nil },
            set: { if !$0 { playlistIDToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let id = playlistIDToDelete { controller.deletePlaylist(id) }
                playlistIDToDelete = nil
            }
            Button("Cancel", role: .cancel) { playlistIDToDelete = nil }
        }
    }

    private func refresh(_ playlist: SavedPlaylist) {
        refreshingID = playlist.id
        Task {
            do {
                _ = try await controller.refreshPlaylist(playlist)
            } catch {
                refreshError = error.localizedDescription
            }
            refreshingID = nil
        }
    }

    private func addByURL() {
        let trimmed = addURLText.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed), url.scheme == "http" || url.scheme == "https" else {
            addError = "Enter a valid http(s) URL."
            return
        }
        let name = addNameText.trimmingCharacters(in: .whitespaces)
        addError = nil
        isAdding = true
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let httpResponse = response as? HTTPURLResponse,
                      (200..<300).contains(httpResponse.statusCode) else {
                    throw WallCastError.badResponse("Server returned an unexpected response.")
                }
                guard let text = String(data: data, encoding: .utf8) else {
                    throw WallCastError.badResponse("Could not decode the playlist file.")
                }
                let channels = M3UPlaylist.parse(text)
                guard !channels.isEmpty else {
                    throw WallCastError.badResponse("No channels found. Make sure this is an IPTV / Extended M3U URL.")
                }
                let resolvedName = name.isEmpty ? (url.host ?? url.lastPathComponent) : name
                controller.savePlaylist(name: resolvedName, sourceURL: url, channels: channels)
                addURLText = ""
                addNameText = ""
                showAddByURL = false
            } catch {
                addError = error.localizedDescription
            }
            isAdding = false
        }
    }
}

// MARK: - Row

private struct PlaylistRowView: View {
    let playlist: SavedPlaylist
    let isRefreshing: Bool
    let onBrowse: () -> Void
    let onRefresh: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(playlist.channels.count) channels")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if playlist.sourceURL != nil {
                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Updated \(playlist.refreshedAt.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if isRefreshing {
                ProgressView().scaleEffect(0.7)
            } else if playlist.sourceURL != nil {
                Button { onRefresh() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .help("Refresh from source URL")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onBrowse() }
        .contextMenu {
            Button("Browse Channels") { onBrowse() }
            if playlist.sourceURL != nil {
                Button("Refresh") { onRefresh() }
            }
            Divider()
            Button("Delete", role: .destructive) { onDelete() }
        }
    }
}

// MARK: - Add by URL sheet

private struct AddPlaylistByURLView: View {
    @Binding var urlText: String
    @Binding var nameText: String
    @Binding var error: String?
    @Binding var isAdding: Bool
    let onAdd: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Playlist by URL")
                .font(.headline)

            LabeledContent("URL") {
                TextField("Playlist URL (http/https)", text: $urlText)
                    .textFieldStyle(.roundedBorder)
            }

            LabeledContent("Name") {
                TextField("My IPTV (optional)", text: $nameText)
                    .textFieldStyle(.roundedBorder)
            }

            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { onCancel() }
                Button("Add Playlist") { onAdd() }
                    .buttonStyle(.borderedProminent)
                    .disabled(urlText.trimmingCharacters(in: .whitespaces).isEmpty || isAdding)
            }

            if isAdding {
                ProgressView("Fetching playlist…")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(20)
        .frame(minWidth: 360)
    }
}
