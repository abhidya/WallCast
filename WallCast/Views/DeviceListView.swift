//  DeviceListView.swift
//  WallCast — discovered renderers & servers, manual-IP fallback, About.
//  MIT License

import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let m3uPlaylist = UTType(filenameExtension: "m3u") ?? .plainText
    static let m3u8Playlist = UTType(filenameExtension: "m3u8") ?? .plainText
}

struct HomeDeviceCopy {
    static let rendererSectionTitle = "Cast to a TV or Projector"
    static let serverSectionTitle = "Browse Shared Media"
    static let otherSectionTitle = "Other Network Devices"
    static let serverQuickActionTitle = "Browse Shared Media"
    static let localMediaReadySubtitle = "Choose files on this device. No account or cloud upload needed."
    static let wallMapperReadySubtitle = "Choose your WallMapper project file. No account or cloud upload needed."
    static let addedManuallyBadge = "· added manually"

    static func serverCountSubtitle(_ count: Int) -> String {
        count == 1 ? "1 library found" : "\(count) libraries found"
    }
}

struct DeviceListView: View {
    @EnvironmentObject private var controller: CastController
    @Binding private var navigationPath: [DLNADevice]
    private let onRequestManualAdd: () -> Void
    @State private var showAbout = false
    @State private var showDiagnostics = false
    @State private var showQuickCastFilePicker = false
    @State private var showWallManifestImporter = false
    @State private var showWallManifestProject = false
    @State private var showWallManifestFolderPicker = false
    @State private var showRendererChooser = false
    @State private var showServerChooser = false
    @State private var quickCastFileURLs: [URL] = []
    @State private var wallManifest: WallMapperManifest?
    @State private var wallManifestImportError: String?
    @State private var wallManifestFolderError = false
    @State private var wallManifestAccessURLs: [URL] = []
    @State private var didApplyQuickCastFixture = false
    @State private var didApplyAboutFixture = false
    @State private var showLinkPrompt = false
    @State private var linkText = ""
    @State private var showFolderEnqueue = false
    @State private var showM3UImporter = false
    @State private var showPlaylistBrowser = false
    @State private var showPlaylistLibrary = false
    @State private var showScreenCastPicker = false
    @State private var showClearRecentConfirm = false
    @State private var m3uChannels: [M3UPlaylist.Entry] = []

    private var savedPlaylistSubtitle: String {
        let n = controller.savedPlaylists.count
        return n == 1 ? "1 playlist saved" : "\(n) playlists saved"
    }

    @ViewBuilder
    private func dlnaDeviceRow(for device: DLNADevice) -> some View {
        NavigationLink(value: device) {
            DeviceRow(device: device, systemImage: "tv")
        }
        .dropDestination(for: URL.self) { urls, _ in
            let fileURLs = urls.filter { $0.isFileURL }
            let webURLs = urls.filter { url -> Bool in
                guard !url.isFileURL, let s = url.scheme else { return false }
                return s == "http" || s == "https"
            }
            guard !fileURLs.isEmpty || !webURLs.isEmpty else { return false }
            Task {
                if let url = fileURLs.first {
                    _ = await controller.castLocalFile(url, to: device)
                    fileURLs.dropFirst().forEach {
                        controller.enqueueItems([PlaybackQueueEntry(localFile: $0)])
                    }
                } else if let url = webURLs.first {
                    _ = await controller.castRemoteURL(url, to: device)
                }
            }
            return true
        }
    }
    @State private var m3uPlaylistName = ""
    @State private var m3uImportError: String?

    init(
        navigationPath: Binding<[DLNADevice]> = .constant([]),
        onRequestManualAdd: @escaping () -> Void = {}
    ) {
        _navigationPath = navigationPath
        self.onRequestManualAdd = onRequestManualAdd
    }

    var body: some View {
        List {
            Section {
                dropZoneHero
            }
            .listRowSeparator(.hidden)

            Section {
                Button {
                    if wallManifest == nil {
                        showWallManifestImporter = true
                    } else {
                        showWallManifestProject = true
                    }
                } label: {
                    QuickActionRow(
                        title: wallManifest?.displayName ?? "Open WallMapper Project",
                        subtitle: wallManifest.map { WallMapperProjectReviewState(manifest: $0).summary }
                            ?? HomeDeviceCopy.wallMapperReadySubtitle,
                        systemImage: wallManifest == nil ? "doc.badge.plus" : "map"
                    )
                }
                .accessibilityIdentifier("home.importWallMapperManifestButton")

                if !controller.savedPlaylists.isEmpty {
                    Button {
                        showPlaylistLibrary = true
                    } label: {
                        QuickActionRow(
                            title: "Saved Playlists",
                            subtitle: savedPlaylistSubtitle,
                            systemImage: "bookmark.fill"
                        )
                    }
                    .accessibilityIdentifier("home.savedPlaylistsButton")
                }

                if !controller.servers.isEmpty {
                    Button {
                        if controller.servers.count == 1, let server = controller.servers.first {
                            navigationPath.append(server)
                        } else {
                            showServerChooser = true
                        }
                    } label: {
                        QuickActionRow(
                            title: HomeDeviceCopy.serverQuickActionTitle,
                            subtitle: controller.servers.count == 1 ? controller.servers[0].friendlyName : HomeDeviceCopy.serverCountSubtitle(controller.servers.count),
                            systemImage: "externaldrive.connected.to.line.below"
                        )
                    }
                }
            }

            if !controller.hasAnyCastTarget && !controller.isDiscovering {
                ContentUnavailableCompatView(
                    onSearchAgain: { controller.refresh() },
                    onAddByIP: onRequestManualAdd,
                    onDiagnostics: { showDiagnostics = true },
                    health: DiscoveryHealth.assess(
                        report: controller.diagnostics,
                        deviceCount: controller.devices.count,
                        isDiscovering: controller.isDiscovering
                    ),
                    onOpenLocalNetworkSettings: {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                )
            }

            if !controller.recentlyCast.isEmpty {
                Section {
                    ForEach(controller.recentlyCast) { entry in
                        RecentCastRow(
                            entry: entry,
                            savedPosition: controller.savedPosition(for: entry),
                            onCast: {
                                Task { await controller.castEntry(entry) }
                            }, onEnqueue: {
                                controller.enqueueItems([entry])
                            }, onRemove: {
                                controller.removeFromRecentlyCast(entry.id)
                            }
                        )
                    }
                } header: {
                    HStack {
                        Text("Recently Cast")
                        Spacer()
                        Button("Clear") { showClearRecentConfirm = true }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .buttonStyle(.plain)
                    }
                }
            }

            if !controller.renderers.isEmpty {
                Section(HomeDeviceCopy.rendererSectionTitle) {
                    let sorted = controller.renderers.sorted {
                        controller.isPinned($0) && !controller.isPinned($1)
                    }
                    ForEach(sorted) { device in
                        dlnaDeviceRow(for: device)
                    }
                }
            }

            if !controller.servers.isEmpty {
                Section(HomeDeviceCopy.serverSectionTitle) {
                    ForEach(controller.servers) { device in
                        NavigationLink(value: device) {
                            DeviceRow(device: device, systemImage: "externaldrive.connected.to.line.below")
                        }
                    }
                }
            }

            let others = controller.devices.filter { $0.kind == .other }
            if !others.isEmpty {
                Section(HomeDeviceCopy.otherSectionTitle) {
                    ForEach(others) { device in
                        DeviceRow(device: device, systemImage: "questionmark.circle")
                    }
                }
            }

            if !controller.chromecasts.isEmpty {
                Section("Chromecast") {
                    ForEach(controller.chromecasts) { device in
                        ChromecastDeviceRow(device: device)
                    }
                }
            }

            #if !MAS_BUILD
            if !controller.airPlayDevices.isEmpty {
                Section("AirPlay") {
                    ForEach(controller.airPlayDevices) { device in
                        AirPlayDeviceRow(device: device)
                    }
                }
            }
            #endif // !MAS_BUILD
        }
        .dropDestination(for: URL.self) { urls, _ in
            handleHomeDrop(urls)
        }
        .navigationTitle("WallCast")
        .toolbar {
            ToolbarItemGroup {
                if controller.isDiscovering {
                    ProgressView()
                }
                Menu {
                    Button {
                        showQuickCastFilePicker = true
                    } label: {
                        Label("Cast Photos, Video, or Music…", systemImage: "square.and.arrow.up.on.square")
                    }
                    Button {
                        presentLinkPrompt()
                    } label: {
                        Label("Cast a Link…", systemImage: "link")
                    }
                    Divider()
                    Button {
                        showScreenCastPicker = true
                    } label: {
                        Label(
                            controller.screenCastState == .capturing ? "Screen Cast Active…" : "Share Screen…",
                            systemImage: controller.screenCastState == .capturing ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle"
                        )
                    }
                    .accessibilityIdentifier("home.shareScreenButton")
                    Button {
                        showFolderEnqueue = true
                    } label: {
                        Label("Add Folder to Queue…", systemImage: "folder.badge.plus")
                    }
                    .accessibilityIdentifier("home.addFolderToQueueButton")
                    Button {
                        showM3UImporter = true
                    } label: {
                        Label("Browse IPTV Channels…", systemImage: "list.bullet.rectangle.portrait")
                    }
                    .accessibilityIdentifier("home.browsePlaylistButton")
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .accessibilityIdentifier("home.addMenuButton")
                Button {
                    controller.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                Menu {
                    Button {
                        showAbout = true
                    } label: {
                        Label("About WallCast", systemImage: "info.circle")
                    }
                    .accessibilityIdentifier("home.aboutButton")
                    Button {
                        onRequestManualAdd()
                    } label: {
                        Label(ManualAddCopy.title, systemImage: "plus.circle")
                    }
                    Button {
                        showDiagnostics = true
                    } label: {
                        Label("Diagnostics", systemImage: "wrench.and.screwdriver")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("home.moreButton")
            }
        }
        .onAppear {
            if controller.devices.isEmpty { controller.refresh() }
            applyAboutFixtureIfNeeded()
            applyQuickCastFixtureIfNeeded()
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
        .sheet(isPresented: $showDiagnostics) {
            DiagnosticsView(report: controller.diagnostics)
        }
        .confirmationDialog(
            HomeDeviceCopy.serverQuickActionTitle,
            isPresented: $showServerChooser,
            titleVisibility: .visible
        ) {
            ForEach(controller.servers) { server in
                Button(server.friendlyName) {
                    navigationPath.append(server)
                }
            }
            Button("Cancel", role: .cancel) { }
        }
        .confirmationDialog("Clear recently cast list?", isPresented: $showClearRecentConfirm, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { controller.clearRecentlyCast() }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showRendererChooser) {
            RendererChooserView(
                title: "Choose TV or projector",
                selection: controller.rendererSelection,
                isDiscovering: controller.isDiscovering,
                onSelect: { renderer in
                    guard !quickCastFileURLs.isEmpty else { return }
                    cast(quickCastFileURLs, to: renderer)
                },
                onRefresh: { controller.refresh() },
                onAddManually: { address in
                    Task { await controller.addManually(address: address) }
                }
            )
        }
        .sheet(isPresented: $showWallManifestProject) {
            if let manifest = wallManifest {
                WallMapperManifestView(
                    manifest: manifest,
                    onCastCategory: castManifestCategory,
                    onChooseFolder: {
                        showWallManifestProject = false
                        DispatchQueue.main.async {
                            showWallManifestFolderPicker = true
                        }
                    },
                    onChooseDifferentFile: {
                        showWallManifestProject = false
                        DispatchQueue.main.async {
                            showWallManifestImporter = true
                        }
                    }
                )
            }
        }
        .alert("Could not open project", isPresented: wallManifestImportErrorPresented) {
            Button("Choose Different File") {
                wallManifestImportError = nil
                showWallManifestImporter = true
            }
            Button("OK", role: .cancel) {
                wallManifestImportError = nil
            }
        } message: {
            Text(wallManifestImportError ?? "Choose the project file generated by WallMapper.")
        }
        .alert("Still missing files", isPresented: $wallManifestFolderError) {
            Button("Choose Folder") {
                showWallManifestFolderPicker = true
            }
            Button("OK", role: .cancel) { }
        } message: {
            Text("Choose the folder that contains this WallMapper project's files.")
        }
        .alert("Cast a Link", isPresented: $showLinkPrompt) {
            TextField("Direct video link or .m3u8 stream URL", text: $linkText)
            Button("Cast") {
                let text = linkText
                controller.castRemoteLink(text)
                linkText = ""
            }
            Button("Cancel", role: .cancel) { linkText = "" }
        } message: {
            Text("Paste a direct video link or live-stream URL. Casts now, or adds to Up Next if something's playing.")
        }
        .fileImporter(
            isPresented: $showWallManifestImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleWallManifestImport(result)
        }
        .fileImporter(
            isPresented: $showWallManifestFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            handleWallManifestFolder(result)
        }
        .fileImporter(
            isPresented: $showQuickCastFilePicker,
            allowedContentTypes: [.movie, .video, .audio, .image],
            allowsMultipleSelection: true
        ) { result in
            handleQuickCastImport(result)
        }
        .fileImporter(
            isPresented: $showFolderEnqueue,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            handleFolderEnqueue(result)
        }
        .fileImporter(
            isPresented: $showM3UImporter,
            allowedContentTypes: [.m3uPlaylist, .m3u8Playlist],
            allowsMultipleSelection: false
        ) { result in
            handleM3UImport(result)
        }
        .sheet(isPresented: $showPlaylistBrowser) {
            PlaylistBrowserView(channels: m3uChannels, playlistName: m3uPlaylistName)
                .environmentObject(controller)
        }
        .sheet(isPresented: $showPlaylistLibrary) {
            PlaylistLibraryView()
                .environmentObject(controller)
        }
        .sheet(isPresented: $showScreenCastPicker) {
            ScreenCastPickerView()
                .environmentObject(controller)
        }
        .onChange(of: controller.castLinkPromptRequested) { _, requested in
            if requested {
                showLinkPrompt = true
                controller.castLinkPromptRequested = false
            }
        }
        .alert("Could not open playlist", isPresented: Binding(
            get: { m3uImportError != nil },
            set: { if !$0 { m3uImportError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(m3uImportError ?? "")
        }
    }

    /// The whole window is a drop target already; the hero makes that the
    /// primary affordance instead of a stack of quick-action buttons.
    private var dropZoneHero: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 34))
                .foregroundStyle(.tint)
            Text("Drop files or links here")
                .font(.headline)
            Text("\(quickCastSubtitle). Anything you drop casts now or joins Up Next.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button {
                    showQuickCastFilePicker = true
                } label: {
                    Label("Choose Files…", systemImage: "square.and.arrow.up.on.square")
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("home.castLocalMediaButton")
                Button {
                    presentLinkPrompt()
                } label: {
                    Label("Cast a Link", systemImage: "link")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.castLinkButton")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .foregroundStyle(.tertiary)
        )
    }

    /// Pre-fills from the clipboard when it holds an http(s) URL, then shows
    /// the Cast a Link prompt. Shared by the hero, the ✚ menu, and ⌘L.
    private func presentLinkPrompt() {
        if let clip = NSPasteboard.general.string(forType: .string) {
            let trimmed = clip.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: trimmed) {
                let scheme = url.scheme ?? ""
                if scheme == "http" || scheme == "https" { linkText = trimmed }
            }
        }
        showLinkPrompt = true
    }

    private var quickCastSubtitle: String {
        switch controller.renderers.count {
        case 0: return controller.isDiscovering ? "Searching for TVs and projectors" : "Choose a file, then add a TV or projector"
        case 1: return "Uses \(controller.displayName(for: controller.renderers[0]))"
        default: return "Choose from \(controller.renderers.count) TVs and projectors"
        }
    }

    private var wallManifestImportErrorPresented: Binding<Bool> {
        Binding(
            get: { wallManifestImportError != nil },
            set: { if !$0 { wallManifestImportError = nil } }
        )
    }

    private var castSourceRouting: CastSourceRouting {
        CastSourceRouting(rendererSelection: controller.rendererSelection)
    }

    private func routeCastSource(_ fileURLs: [URL]) {
        guard let decision = castSourceRouting.decision(for: fileURLs) else { return }
        quickCastFileURLs = fileURLs
        switch decision {
        case .castNow(let renderer):
            cast(fileURLs, to: renderer)
        case .chooseRenderer:
            showRendererChooser = true
        }
    }

    private func handleHomeDrop(_ urls: [URL]) -> Bool {
        let sorted = urls.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
        let fileURLs = sorted.filter(\.isFileURL)
        let webEntries = sorted
            .filter { !$0.isFileURL && ($0.scheme == "http" || $0.scheme == "https") }
            .map { PlaybackQueueEntry(remoteURL: $0) }
        guard !fileURLs.isEmpty || !webEntries.isEmpty else { return false }

        if !fileURLs.isEmpty {
            // Use the same visible renderer-selection recovery as Choose
            // Files. The old direct castEntry path silently queued a drop
            // when no renderer existed, which looked unresponsive.
            routeCastSource(fileURLs)
            if !webEntries.isEmpty { controller.enqueueItems(webEntries) }
        } else if let first = webEntries.first {
            Task { await controller.castEntry(first) }
            if webEntries.count > 1 { controller.enqueueItems(Array(webEntries.dropFirst())) }
        }
        return true
    }

    private func handleQuickCastImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { return }
            routeCastSource(urls)
        case .failure(let error):
            controller.lastError = "Could not choose files: \(error.localizedDescription)"
        }
    }

    private func cast(_ fileURLs: [URL], to renderer: DLNADevice) {
        Task {
            let succeeded = await controller.castLocalFiles(fileURLs, to: renderer)
            quickCastFileURLs = []
            if succeeded {
                navigationPath.append(renderer)
            }
        }
    }

    private func castManifestCategory(_ category: WallMapperManifest.Category) {
        let urls = category.availableMaskURLs
        guard !urls.isEmpty else { return }
        routeCastSource(urls)
    }

    private func applyQuickCastFixtureIfNeeded() {
        guard !didApplyQuickCastFixture else { return }
        let hasFixture = WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastNoRendererFixture)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastSingleRendererFixture)
            || WallCastLaunchArguments.contains(WallCastLaunchArguments.quickCastTwoRendererFixture)
        guard hasFixture else { return }
        didApplyQuickCastFixture = true
        let fixtureURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("WallCastQuickCastFixture.mp4")
        DispatchQueue.main.async {
            routeCastSource([fixtureURL])
        }
    }

    private func applyAboutFixtureIfNeeded() {
        guard !didApplyAboutFixture else { return }
        guard WallCastLaunchArguments.contains(WallCastLaunchArguments.showAbout) else { return }
        didApplyAboutFixture = true
        DispatchQueue.main.async {
            showAbout = true
        }
    }

    private func handleWallManifestImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        do {
            wallManifest = try WallMapperProjectLoader.importProject(from: url)
            releaseWallManifestAccess()
            wallManifestImportError = nil
            showWallManifestProject = true
        } catch {
            wallManifestImportError = WallMapperProjectLoader.importErrorMessage(for: error)
        }
    }

    private func handleWallManifestFolder(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result,
              let folder = urls.first,
              let manifest = wallManifest else {
            return
        }

        let didStartAccess = folder.startAccessingSecurityScopedResource()
        if didStartAccess {
            wallManifestAccessURLs.append(folder)
        }

        let availableBefore = manifest.availableMaskCount
        let updated = manifest.resolvingMasks(relativeTo: folder)
        wallManifest = updated
        showWallManifestProject = true

        if WallMapperProjectLoader.folderStillMissingFiles(before: availableBefore, resolved: updated) {
            wallManifestFolderError = true
        }
    }

    private func releaseWallManifestAccess() {
        wallManifestAccessURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        wallManifestAccessURLs.removeAll()
    }

    private func handleFolderEnqueue(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let folderURL = urls.first else { return }
        guard folderURL.startAccessingSecurityScopedResource() else { return }
        defer { folderURL.stopAccessingSecurityScopedResource() }
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        let playable = contents
            .filter { url in
                guard let isRegular = try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile, isRegular else { return false }
                let mime = LocalFileServer.mimeType(for: url.pathExtension)
                return mime.hasPrefix("video") || mime.hasPrefix("audio") || mime.hasPrefix("image")
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !playable.isEmpty else { return }
        let entries = playable.map { PlaybackQueueEntry(localFile: $0) }
        controller.enqueueItems(entries)
    }

    private func handleM3UImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            m3uImportError = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else {
                m3uImportError = "Access denied to \(url.lastPathComponent)."
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let channels = M3UPlaylist.parse(text)
                if channels.isEmpty {
                    m3uImportError = "No channels found in \(url.lastPathComponent). Make sure it's an IPTV / Extended M3U playlist."
                } else {
                    m3uChannels = channels
                    m3uPlaylistName = url.deletingPathExtension().lastPathComponent
                    showPlaylistBrowser = true
                }
            } catch {
                m3uImportError = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }
}

struct QuickActionRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct DeviceRow: View {
    let device: DLNADevice
    let systemImage: String
    @EnvironmentObject private var controller: CastController
    @State private var showRenameAlert = false
    @State private var renameText = ""

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(controller.displayName(for: device))
                        .font(.headline)
                    if controller.isPinned(device) {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                    }
                    if controller.deviceAliases[device.id] != nil {
                        Image(systemName: "pencil.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if device.kind == .renderer,
                       controller.preferredRendererID == device.id,
                       !controller.nowCastingTitle.isEmpty {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption2)
                            .foregroundStyle(.green)
                            .help("Currently casting")
                    }
                }
                HStack(spacing: 4) {
                    if !device.manufacturer.isEmpty { Text(device.manufacturer) }
                    if !device.modelName.isEmpty { Text("· \(device.modelName)") }
                    if device.manuallyAdded { Text(HomeDeviceCopy.addedManuallyBadge) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            if device.kind == .renderer,
               !controller.nowCastingTitle.isEmpty,
               device.id != controller.preferredRendererID {
                Button("Move Cast Here") {
                    controller.transferCast(to: device)
                }
                Divider()
            }
            Button(controller.isPinned(device) ? "Unpin from Top" : "Pin to Top") {
                controller.togglePin(for: device)
            }
            Divider()
            Button("Rename Device…") {
                renameText = controller.displayName(for: device)
                showRenameAlert = true
            }
            if controller.deviceAliases[device.id] != nil {
                Button("Reset Name") {
                    controller.setAlias("", for: device)
                }
            }
        }
        .alert("Rename Device", isPresented: $showRenameAlert) {
            TextField("Device name", text: $renameText)
            Button("Rename") { controller.setAlias(renameText, for: device) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a custom name for \(device.friendlyName).")
        }
    }
}

// MARK: - ChromecastDeviceRow

private struct ChromecastDeviceRow: View {
    let device: ChromecastDevice
    @EnvironmentObject private var controller: CastController
    @State private var showCastSheet = false

    var body: some View {
        Button {
            showCastSheet = true
        } label: {
            HStack {
                Image(systemName: "tv.badge.wifi")
                    .foregroundStyle(.orange)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.friendlyName)
                        .font(.body)
                    if !device.model.isEmpty {
                        Text(device.model)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if controller.activeChromecastDevice == device {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .foregroundStyle(.orange)
                }
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showCastSheet) {
            ChromecastCastSheet(device: device)
                .environmentObject(controller)
        }
    }
}

private struct ChromecastCastSheet: View {
    let device: ChromecastDevice
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss
    @State private var isCasting = false
    @State private var pasteURL = ""

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "tv.badge.wifi").foregroundStyle(.orange)
                Text(device.friendlyName).font(.headline)
            }
            .padding(.top)

            if !controller.upNext.queue.entries.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Up Next (\(controller.upNext.queue.entries.count) item(s))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let first = controller.upNext.queue.entries.first {
                        Text(first.title.isEmpty ? "Untitled" : first.title).lineLimit(1)
                    }
                    Button(isCasting ? "Casting…" : "Cast Up Next") {
                        guard let entry = controller.upNext.queue.entries.first else { return }
                        isCasting = true
                        Task {
                            await controller.castViaChromecast(entry, to: device)
                            isCasting = false
                            dismiss()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(isCasting)
                }
                .padding()
                .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Paste a link").font(.subheadline).foregroundStyle(.secondary)
                TextField("Paste a media link", text: $pasteURL)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Button("Cast Link") {
                    guard let url = URL(string: pasteURL),
                          url.scheme == "http" || url.scheme == "https" else { return }
                    isCasting = true
                    Task {
                        let entry = PlaybackQueueEntry(remoteURL: url)
                        await controller.castViaChromecast(entry, to: device)
                        isCasting = false
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(pasteURL.isEmpty || isCasting)
            }
            .padding()
            .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            if controller.activeChromecastDevice == device {
                Button("Disconnect", role: .destructive) {
                    controller.disconnectChromecast()
                    dismiss()
                }
            }

            Spacer()
            Button("Close") { dismiss() }
                .padding(.bottom)
        }
        .padding(.horizontal)
        .frame(minWidth: 320, minHeight: 400)
    }
}

#if !MAS_BUILD
// MARK: - AirPlayDeviceRow

private struct AirPlayDeviceRow: View {
    let device: AirPlayDevice
    @EnvironmentObject private var controller: CastController
    @State private var showSheet = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "airplayvideo")
                .foregroundStyle(.blue)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.friendlyName)
                    .fontWeight(.medium)
                if !device.model.isEmpty {
                    Text(device.model)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if controller.activeAirPlayDevice == device {
                Image(systemName: "speaker.wave.2.fill")
                    .foregroundStyle(.green)
                    .font(.caption)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { showSheet = true }
        .sheet(isPresented: $showSheet) {
            AirPlayCastSheet(device: device)
                .environmentObject(controller)
        }
        .contextMenu {
            if controller.activeAirPlayDevice == device {
                Button("Disconnect AirPlay") { controller.disconnectAirPlay() }
            }
        }
    }
}

private struct AirPlayCastSheet: View {
    let device: AirPlayDevice
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "airplayvideo")
                .font(.system(size: 44))
                .foregroundStyle(.blue)
            Text(device.friendlyName)
                .font(.title2.weight(.semibold))
            if !device.model.isEmpty {
                Text(device.model)
                    .foregroundStyle(.secondary)
            }

            if controller.upNext.nextUp == nil {
                Text("Nothing in Up Next. Add items first.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Button("Cast Up Next to \(device.friendlyName)") {
                    guard let entry = controller.upNext.nextUp else { return }
                    Task { await controller.castViaAirPlay(entry, to: device) }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
            }

            if controller.activeAirPlayDevice == device {
                Button("Disconnect", role: .destructive) {
                    controller.disconnectAirPlay()
                    dismiss()
                }
            }

            Button("Cancel") { dismiss() }
                .buttonStyle(.borderless)
        }
        .padding(32)
        .frame(minWidth: 320, minHeight: 300)
    }
}
#endif // !MAS_BUILD

/// Empty-state view that also works on macOS 13 / iOS 16 (no ContentUnavailableView).
struct ContentUnavailableCompatView: View {
    let onSearchAgain: () -> Void
    let onAddByIP: () -> Void
    let onDiagnostics: () -> Void
    let health: DiscoveryHealth
    let onOpenLocalNetworkSettings: () -> Void

    init(
        onSearchAgain: @escaping () -> Void = {},
        onAddByIP: @escaping () -> Void = {},
        onDiagnostics: @escaping () -> Void = {},
        health: DiscoveryHealth = .pending,
        onOpenLocalNetworkSettings: @escaping () -> Void = {}
    ) {
        self.onSearchAgain = onSearchAgain
        self.onAddByIP = onAddByIP
        self.onDiagnostics = onDiagnostics
        self.health = health
        self.onOpenLocalNetworkSettings = onOpenLocalNetworkSettings
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("No devices found yet")
                .font(.headline)
            Text("Make sure your TV or projector is on and on the same Wi-Fi. If it still doesn't appear, add it by IP.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            healthGuidance
            ViewThatFits(in: .horizontal) {
                HStack {
                    recoveryButtons
                }
                VStack {
                    recoveryButtons
                }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private var healthGuidance: some View {
        switch health {
        case .silentNetwork:
            VStack(spacing: 8) {
                Text("No device on the network replied at all. If WallCast's Local Network permission is off, macOS blocks discovery silently — check Privacy & Security.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    onOpenLocalNetworkSettings()
                } label: {
                    Label("Open Local Network Settings", systemImage: "lock.shield")
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("empty.localNetworkSettingsButton")
            }
            .padding(.top, 2)
        case .repliesButNoDevices:
            Text("Devices replied, but none could be read as a TV or media server — open Diagnostics to see what failed.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .pending, .devicesFound:
            EmptyView()
        }
    }

    private var recoveryButtons: some View {
        Group {
            Button {
                onSearchAgain()
            } label: {
                Label("Search Again", systemImage: "arrow.clockwise")
            }
            .accessibilityIdentifier("empty.searchAgainButton")
            Button {
                onAddByIP()
            } label: {
                Label(ManualAddCopy.title, systemImage: "plus.circle")
            }
            .accessibilityIdentifier("empty.addTVManuallyButton")
            Button {
                onDiagnostics()
            } label: {
                Label("Diagnostics", systemImage: "wrench.and.screwdriver")
            }
            .accessibilityIdentifier("empty.diagnosticsButton")
        }
    }
}

private struct RecentCastRow: View {
    let entry: PlaybackQueueEntry
    let savedPosition: TimeInterval?
    let onCast: () -> Void
    let onEnqueue: () -> Void
    let onRemove: () -> Void

    private var remoteURL: URL? {
        if case .remoteURL(let url) = entry.source { return url }
        return nil
    }

    private func copyURL(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    var body: some View {
        HStack {
            Image(systemName: entry.systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayTitle)
                    .lineLimit(1)
                if let pos = savedPosition {
                    Text("Resume from \(UPnPTime.format(pos))")
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                } else if case .remoteURL(let url) = entry.source {
                    Text(url.host ?? url.absoluteString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if case .serverItem(let item) = entry.source {
                    Text(item.upnpClass)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let url = remoteURL {
                Button { copyURL(url) } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Copy URL")
            }
            Button(action: onCast) {
                Image(systemName: "play.circle")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
        .contextMenu {
            Button("Play Now") { onCast() }
            Button("Add to Up Next") { onEnqueue() }
            if let url = remoteURL {
                Divider()
                Button("Copy URL") { copyURL(url) }
                Button("Open in Browser") { NSWorkspace.shared.open(url) }
            }
            Divider()
            Button("Remove from History", role: .destructive) { onRemove() }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("Remove", role: .destructive) { onRemove() }
        }
    }
}
