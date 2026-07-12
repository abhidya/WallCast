//  ServerBrowserView.swift
//  WallCast — browse a DLNA media server and fling items to a renderer.
//  MIT License

import SwiftUI

struct ServerBrowserView: View {
    @EnvironmentObject private var controller: CastController
    let server: DLNADevice
    let objectID: String
    let title: String

    @State private var items: [MediaItem] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var itemToCast: MediaItem?
    @State private var showDiagnostics = false
    @State private var searchText = ""
    @State private var kindFilter: PlaybackQueueEntry.MediaKind? = nil
    @AppStorage("serverBrowser.sortOrder") private var sortOrderRaw: String = ServerSortOrder.server.rawValue
    private var sortOrder: ServerSortOrder { ServerSortOrder(rawValue: sortOrderRaw) ?? .server }

    private var filteredItems: [MediaItem] {
        var result = items
        if !searchText.isEmpty {
            result = result.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }
        if let kind = kindFilter {
            result = result.filter { $0.isContainer || PlaybackQueueEntry.MediaKind(item: $0) == kind }
        }
        // Containers always stay in server order; sort only playable items
        let containers = result.filter { $0.isContainer }
        var playable = result.filter { !$0.isContainer }
        switch sortOrder {
        case .server: break
        case .nameAsc: playable.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .nameDesc: playable.sort { $0.title.localizedCompare($1.title) == .orderedDescending }
        case .duration: playable.sort { $0.duration > $1.duration }
        }
        return containers + playable
    }

    var body: some View {
        List {
            if let loadError {
                RecoveryNotice(
                    suggestion: RecoverySuggestion.make(from: loadError, context: .serverBrowse),
                    onAction: handleRecoveryAction
                )
            }
            if filteredItems.isEmpty && !isLoading && loadError == nil {
                let label: String = kindFilter.map { k in
                    switch k {
                    case .video: return "No video items"
                    case .audio: return "No audio items"
                    case .image: return "No photo items"
                    case .other: return "No items"
                    }
                } ?? "No items"
                Text(label)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
                    .listRowSeparator(.hidden)
            }
            ForEach(filteredItems) { item in
                if item.isContainer {
                    HStack(spacing: 8) {
                        NavigationLink {
                            ServerBrowserView(server: server, objectID: item.id, title: item.title)
                        } label: {
                            Label(item.title, systemImage: item.systemImage)
                        }
                        Spacer(minLength: 8)
                        Button {
                            Task { await enqueueFolder(item) }
                        } label: {
                            Image(systemName: "text.badge.plus")
                        }
                        .buttonStyle(.plain)
                        .help("Add all items in this folder to Up Next")
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            itemToCast = item
                        } label: {
                            HStack(spacing: 6) {
                                if let artURL = item.artworkURL {
                                    AsyncImage(url: artURL) { phase in
                                        if let img = phase.image {
                                            img.resizable().aspectRatio(contentMode: .fill)
                                        } else {
                                            Image(systemName: item.systemImage).foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 32, height: 32)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                } else {
                                    Image(systemName: item.systemImage)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .lineLimit(1)
                                    if item.duration > 0 {
                                        Text(UPnPTime.format(item.duration))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(item.resourceURL == nil)
                        .accessibilityIdentifier("serverBrowser.playNowButton")

                        Spacer(minLength: 8)

                        if !controller.nowCastingTitle.isEmpty {
                            Button {
                                controller.enqueueServerItem(item)
                            } label: {
                                Image(systemName: "text.badge.plus")
                            }
                            .buttonStyle(.plain)
                            .disabled(item.resourceURL == nil)
                            .help("Add to Up Next")
                            .accessibilityIdentifier("serverBrowser.addToQueueButton")
                        }
                    }
                }
            }
            if isLoading {
                HStack {
                    ProgressView()
                    Text("Loading…").foregroundStyle(.secondary)
                }
            }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Filter items")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Picker("Type", selection: $kindFilter) {
                    Text("All").tag(Optional<PlaybackQueueEntry.MediaKind>.none)
                    Image(systemName: "film").tag(Optional<PlaybackQueueEntry.MediaKind>.some(.video))
                    Image(systemName: "music.note").tag(Optional<PlaybackQueueEntry.MediaKind>.some(.audio))
                    Image(systemName: "photo").tag(Optional<PlaybackQueueEntry.MediaKind>.some(.image))
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                .help("Filter by media type")
            }
            ToolbarItem(placement: .automatic) {
                Menu {
                    ForEach(ServerSortOrder.allCases) { order in
                        Button {
                            sortOrderRaw = order.rawValue
                        } label: {
                            HStack {
                                Text(order.label)
                                if sortOrder == order { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .help("Sort order")
            }
            ToolbarItem(placement: .primaryAction) {
                let playableItems = items.filter { !$0.isContainer }
                if !playableItems.isEmpty {
                    Menu {
                        Button {
                            controller.enqueueItems(playableItems.map { PlaybackQueueEntry(serverItem: $0) })
                        } label: {
                            Label("Enqueue All", systemImage: "text.badge.plus")
                        }
                        Button {
                            var entries = playableItems.map { PlaybackQueueEntry(serverItem: $0) }
                            entries.shuffle()
                            controller.enqueueItems(entries)
                        } label: {
                            Label("Shuffle All into Up Next", systemImage: "shuffle")
                        }
                    } label: {
                        Label("Enqueue", systemImage: "text.badge.plus")
                    }
                    .help("Add all \(playableItems.count) items to Up Next")
                }
            }
        }
        .navigationTitle(title)
        .task(id: objectID) { await load() }
        .sheet(isPresented: $showDiagnostics) {
            DiagnosticsView(report: controller.diagnostics)
        }
        .sheet(isPresented: castDialogShown) {
            RendererChooserView(
                title: "Cast \"\(itemToCast?.title ?? "")\" to",
                selection: controller.rendererSelection,
                isDiscovering: controller.isDiscovering,
                onSelect: { renderer in
                    if let item = itemToCast {
                        Task { await controller.castServerItem(item, to: renderer) }
                    }
                    itemToCast = nil
                },
                onRefresh: { controller.refresh() },
                onAddManually: { address in
                    Task { await controller.addManually(address: address) }
                }
            )
        }
    }

    private func handleRecoveryAction(_ action: RecoverySuggestion.Action) {
        recoveryRouter(action)
    }

    private var recoveryRouter: RecoveryActionRouter {
        RecoveryActionRouter(
            fallback: { showDiagnostics = true },
            handlers: [
                .retry: { Task { await load() } },
                .searchAgain: { Task { await load() } },
                .openDiagnostics: { showDiagnostics = true },
                .resumePlayback: { Task { await controller.resumePlayback() } },
            ]
        )
    }

    private var castDialogShown: Binding<Bool> {
        Binding(
            get: { itemToCast != nil },
            set: { if !$0 { itemToCast = nil } }
        )
    }

    private func load() async {
        isLoading = true
        loadError = nil
        do {
            items = try await ContentDirectoryClient(device: server).browse(objectID: objectID)
        } catch {
            loadError = error.localizedDescription
            controller.recordServerBrowseFailure(server: server, objectID: objectID, error: error)
        }
        isLoading = false
    }

    private func enqueueFolder(_ container: MediaItem) async {
        do {
            let children = try await ContentDirectoryClient(device: server).browse(objectID: container.id)
            let entries = children.filter { !$0.isContainer }.map { PlaybackQueueEntry(serverItem: $0) }
            controller.enqueueItems(entries)
        } catch {
            controller.lastError = "Could not load \(container.title): \(error.localizedDescription)"
        }
    }
}

private enum ServerSortOrder: String, CaseIterable, Identifiable {
    case server   = "server"
    case nameAsc  = "nameAsc"
    case nameDesc = "nameDesc"
    case duration = "duration"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .server:   return "Default (server order)"
        case .nameAsc:  return "Name A→Z"
        case .nameDesc: return "Name Z→A"
        case .duration: return "Longest First"
        }
    }
}
