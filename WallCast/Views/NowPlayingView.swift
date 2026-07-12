//  NowPlayingView.swift
//  WallCast — full transport controls. Free. Like they should be.
//  MIT License

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CoreImage.CIFilterBuiltins

struct NowPlayingVisibility: Equatable {
    let hasActiveCast: Bool
    let isShowingPhoto: Bool
    let hasSubtitleQuery: Bool
    let hasSubtitleResults: Bool
    let hasSubtitleError: Bool
    let hasLoadedSubtitle: Bool
    let isSearchingSubtitles: Bool
    let isLoadingSubtitle: Bool

    var showsPlaybackControls: Bool {
        hasActiveCast
    }

    var showsTimedMediaControls: Bool {
        hasActiveCast && !isShowingPhoto
    }

    var showsSubtitleSection: Bool {
        showsTimedMediaControls
            && (hasSubtitleQuery
                || hasSubtitleResults
                || hasSubtitleError
                || hasLoadedSubtitle
                || isSearchingSubtitles
                || isLoadingSubtitle)
    }
}

struct NowPlayingView: View {
    @EnvironmentObject private var controller: CastController
    let renderer: DLNADevice

    @State private var showFilePicker = false
    @State private var showSubtitleFilePicker = false
    @State private var showSubtitleSettings = false
    @State private var scrubPosition: Double = 0
    @State private var isScrubbing = false
    @State private var volume: Double = 50
    @State private var keyMonitor: Any?
    @AppStorage("seekStep") private var seekStep: Int = 15
    @State private var queueSearch = ""
    @State private var queueSearchActive = false
    @State private var showAllSubtitleResults = false
    @State private var showSaveQueueAlert = false
    @State private var saveQueueName = ""
    @State private var editingTimestamp = false
    @State private var timestampInput = ""
    @State private var showClearQueueConfirm = false
    @State private var showJamPopover = false
    @FocusState private var timestampFieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if controller.screenCastState == .capturing {
                    screenCastBanner
                }
                header
                castButton
                autocastSection
                if visibility.showsTimedMediaControls {
                    positionSection
                }
                if visibility.showsPlaybackControls {
                    transportButtons
                    slideshowSection
                }
                if visibility.showsTimedMediaControls {
                    volumeSection
                }
                if visibility.showsPlaybackControls {
                    queueSection
                }
                if visibility.showsSubtitleSection {
                    subtitleSection
                }
            }
            .padding()
        }
        .dropDestination(for: URL.self) { urls, _ in
            let subtitleExtensions: Set<String> = ["srt", "vtt", "ass", "ssa"]
            if urls.count == 1, let url = urls.first, url.isFileURL,
               subtitleExtensions.contains(url.pathExtension.lowercased()) {
                Task { await controller.loadLocalSubtitle(url) }
                return true
            }
            let fileEntries = urls.filter { $0.isFileURL }.map { PlaybackQueueEntry(localFile: $0) }
            let webEntries = urls
                .filter { !$0.isFileURL && ($0.scheme == "http" || $0.scheme == "https") }
                .map { PlaybackQueueEntry(remoteURL: $0) }
            let all = fileEntries + webEntries
            guard !all.isEmpty else { return false }
            controller.enqueueItems(all)
            return true
        }
        .navigationTitle(controller.displayName(for: renderer))
        .navigationSubtitle(controller.nowCastingTitle.isEmpty ? "" : "▶ \(controller.nowCastingTitle)")
        .toolbar {
            ToolbarItem {
                Button {
                    showJamPopover = true
                } label: {
                    Image(systemName: controller.jamEnabled ? "person.2.wave.2.fill" : "person.2.wave.2")
                }
                .foregroundStyle(controller.jamEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .help(controller.jamEnabled ? "Jam is on — guests can add to Up Next" : "Jam — let others add to Up Next")
                .accessibilityIdentifier("nowPlaying.jamButton")
                .popover(isPresented: $showJamPopover, arrowEdge: .bottom) {
                    jamSection
                        .padding()
                        .frame(width: 360)
                }
            }
        }
        .onAppear {
            controller.rememberRenderer(renderer)
            controller.startPolling(renderer: renderer)
            volume = Double(controller.playback.volume)
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [controller] event in
                // Don't steal from text fields.
                if NSApp.keyWindow?.firstResponder is NSText { return event }
                guard !event.isARepeat else { return event }
                switch event.keyCode {
                case 49: // Space → play / pause
                    if controller.playback.isPlaying { controller.pause() } else { controller.play() }
                    return nil
                case 123: // ← → seek back
                    controller.seek(to: max(0, controller.playback.position - TimeInterval(seekStep)))
                    return nil
                case 124: // → → seek forward
                    controller.seek(to: controller.playback.position + TimeInterval(seekStep))
                    return nil
                case 125: // ↓ → volume -5
                    controller.setVolume(max(0, controller.playback.volume - 5))
                    return nil
                case 126: // ↑ → volume +5
                    controller.setVolume(min(100, controller.playback.volume + 5))
                    return nil
                default:
                    return event
                }
            }
        }
        .onDisappear {
            if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
            // Keep polling only if something is casting.
            if controller.nowCastingTitle.isEmpty { controller.stopPolling() }
        }
        .onChange(of: controller.playback.volume) { _, newValue in
            if !isScrubbing { volume = Double(newValue) }
        }
        .onChange(of: controller.subtitleResults) { _, results in
            if results.isEmpty { showAllSubtitleResults = false }
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.movie, .video, .audio, .image],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                Task { await controller.castLocalFiles(urls, to: renderer) }
            }
        }
        .sheet(isPresented: $showSubtitleSettings) {
            SubtitleSettingsView()
                .environmentObject(controller)
        }
        .fileImporter(
            isPresented: $showSubtitleFilePicker,
            allowedContentTypes: subtitleContentTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task { await controller.loadLocalSubtitle(url) }
            }
        }
        .alert("Save Queue as Playlist", isPresented: $showSaveQueueAlert) {
            TextField("Playlist name", text: $saveQueueName)
            Button("Save") {
                let name = saveQueueName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                controller.saveQueueAsPlaylist(name: name)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Remote links in the current queue will be saved to your Playlist Library.")
        }
        .confirmationDialog("Clear all items from the queue?", isPresented: $showClearQueueConfirm, titleVisibility: .visible) {
            Button("Clear All", role: .destructive) { controller.clearQueue() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var screenCastBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.on.rectangle.fill")
                .foregroundStyle(.purple)
            Text("Screen Cast Active")
                .fontWeight(.semibold)
            Spacer()
            Button("Stop") { controller.stopScreenCast() }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
    }

    private var header: some View {
        VStack(spacing: 8) {
            headerArtwork
            Text(controller.nowCastingTitle.isEmpty ? "Ready to cast" : controller.nowCastingTitle)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(headerStatusText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top)
    }

    @ViewBuilder private var headerArtwork: some View {
        let current = controller.upNext.current
        let serverArtURL: URL? = {
            if let c = current, case .serverItem(let item) = c.source { return item.artworkURL }
            return nil
        }()

        if let current, let thumb = controller.videoThumbnails[current.id] {
            Image(nsImage: thumb)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else if let artURL = serverArtURL {
            AsyncImage(url: artURL) { phase in
                if let img = phase.image {
                    img.resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 80, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    headerDefaultIcon
                }
            }
        } else {
            headerDefaultIcon
        }
    }

    private var headerDefaultIcon: some View {
        let kind = controller.upNext.current?.mediaKind
        let name: String
        switch kind {
        case .audio:
            name = controller.playback.isPlaying ? "music.note.tv.fill" : "music.note.tv"
        case .image:
            name = "photo.tv"
        default:
            name = controller.playback.isPlaying ? "play.tv.fill" : "tv"
        }
        return Image(systemName: name)
            .font(.system(size: 56))
            .foregroundStyle(.tint)
    }

    private var visibility: NowPlayingVisibility {
        NowPlayingVisibility(
            hasActiveCast: !controller.nowCastingTitle.isEmpty,
            isShowingPhoto: controller.isShowingPhoto,
            hasSubtitleQuery: !controller.subtitleSearchQuery.isEmpty,
            hasSubtitleResults: !controller.subtitleResults.isEmpty,
            hasSubtitleError: controller.subtitleSearchError != nil || controller.subtitleLoadError != nil,
            hasLoadedSubtitle: controller.loadedSubtitleName != nil,
            isSearchingSubtitles: controller.isSearchingSubtitles,
            isLoadingSubtitle: controller.isLoadingSubtitle
        )
    }

    private var headerStatusText: String {
        if controller.nowCastingTitle.isEmpty {
            return "Choose media from this Mac"
        }
        if controller.isShowingPhoto {
            return "Photo"
        }
        return controller.playback.transportState
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }

    private var positionSection: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { isScrubbing ? scrubPosition : controller.playback.position },
                    set: { scrubPosition = $0 }
                ),
                in: 0...max(controller.playback.duration, 1),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing { controller.seek(to: scrubPosition) }
                }
            )
            .disabled(controller.playback.duration <= 0)
            HStack {
                Group {
                    if editingTimestamp {
                        TextField("", text: $timestampInput)
                            .textFieldStyle(.plain)
                            .frame(width: 68)
                            .focused($timestampFieldFocused)
                            .onSubmit { commitTimestampEdit() }
                            .onExitCommand { editingTimestamp = false }
                    } else {
                        Text(UPnPTime.format(controller.playback.position))
                            .underline(controller.playback.duration > 0)
                            .onTapGesture {
                                guard controller.playback.duration > 0 else { return }
                                timestampInput = UPnPTime.format(controller.playback.position)
                                editingTimestamp = true
                            }
                            .help(controller.playback.duration > 0 ? "Click to jump to a specific time" : "")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(editingTimestamp ? .primary : .secondary)
                Spacer()
                let remaining = controller.playback.duration - controller.playback.position
                if controller.playback.duration > 0 && remaining >= 0 {
                    Text("–\(UPnPTime.format(remaining))")
                } else {
                    Text(UPnPTime.format(controller.playback.duration))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .onChange(of: editingTimestamp) { _, editing in
            if editing { timestampFieldFocused = true }
        }
    }

    private func commitTimestampEdit() {
        if let t = UPnPTime.parseInput(timestampInput) {
            let cap = controller.playback.duration > 0 ? controller.playback.duration : TimeInterval.infinity
            controller.seek(to: max(0, min(t, cap)))
        }
        editingTimestamp = false
    }

    private var transportButtons: some View {
        HStack(spacing: 36) {
            if !controller.isShowingPhoto {
                Button { controller.skipToPrevious() } label: {
                    Image(systemName: "backward.end.fill").font(.title2)
                }
                .disabled(controller.nowCastingTitle.isEmpty)
                Button { controller.seek(to: max(0, controller.playback.position - TimeInterval(seekStep))) } label: {
                    Image(systemName: "gobackward.\(seekStep)").font(.title2)
                }
                .help("Seek Back \(seekStep) s (⌘←)")
                .contextMenu {
                    ForEach([5, 10, 15, 30, 45, 60], id: \.self) { step in
                        Button("\(step) s") { seekStep = step }
                    }
                }
                Button {
                    controller.playback.isPlaying ? controller.pause() : controller.play()
                } label: {
                    Image(systemName: controller.playback.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 52))
                }
                Button { controller.seek(to: controller.playback.position + TimeInterval(seekStep)) } label: {
                    Image(systemName: "goforward.\(seekStep)").font(.title2)
                }
                .help("Seek Forward \(seekStep) s (⌘→)")
                .contextMenu {
                    ForEach([5, 10, 15, 30, 45, 60], id: \.self) { step in
                        Button("\(step) s") { seekStep = step }
                    }
                }
                Button { controller.skipToNext() } label: {
                    Image(systemName: "forward.end.fill").font(.title2)
                }
                .disabled(controller.playbackQueue.isEmpty)
                .help(controller.upNext.nextUp.map { "Next: \($0.displayTitle)" } ?? "Skip to Next")
            }
            Button {
                controller.setLooping(!controller.playbackQueue.isLooping)
            } label: {
                Image(systemName: "repeat")
                    .font(.title2)
                    .foregroundStyle(controller.playbackQueue.isLooping ? Color.accentColor : Color.secondary)
            }
            .accessibilityLabel(controller.playbackQueue.isLooping ? "Loop On" : "Loop Off")
            .accessibilityIdentifier("nowPlaying.loopButton")
            Button { controller.stop() } label: {
                Image(systemName: "stop.circle").font(.title2)
            }
            sleepTimerMenu
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }

    private var sleepTimerMenu: some View {
        Menu {
            ForEach([15, 30, 60, 90], id: \.self) { min in
                Button("\(min) min") { controller.setSleepTimer(minutes: min) }
            }
            if controller.sleepTimerEndDate != nil {
                Divider()
                Button("Cancel") { controller.setSleepTimer(minutes: 0) }
            }
        } label: {
            SleepTimerLabel(endDate: controller.sleepTimerEndDate)
        }
        .accessibilityLabel("Sleep Timer")
    }

    private var volumeSection: some View {
        HStack(spacing: 12) {
            Button { controller.toggleMute() } label: {
                Image(systemName: controller.playback.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            }
            .buttonStyle(.plain)
            Slider(value: $volume, in: 0...100) { editing in
                if !editing { controller.setVolume(Int(volume)) }
            }
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var slideshowSection: some View {
        if controller.canControlPhotoSlideshow {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Label("Slideshow", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                    Spacer(minLength: 8)
                    if let position = controller.photoSlideshowPositionLabel {
                        Text(position)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .accessibilityLabel(position)
                            .accessibilityIdentifier("nowPlaying.slideshowPhotoCountLabel")
                    }
                }

                HStack(spacing: 18) {
                    Button {
                        controller.showPreviousPhoto()
                    } label: {
                        Image(systemName: "backward.end")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.canShowPreviousPhoto)
                    .help("Previous photo")
                    .accessibilityLabel("Previous Photo")
                    .accessibilityIdentifier("nowPlaying.slideshowPreviousButton")

                    Button {
                        controller.setPhotoSlideshowEnabled(!controller.photoSlideshow.isEnabled)
                    } label: {
                        Image(systemName: controller.photoSlideshow.isEnabled ? "pause.circle" : "play.circle")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .help(controller.photoSlideshow.isEnabled ? "Pause slideshow" : "Start slideshow")
                    .accessibilityLabel(controller.photoSlideshow.isEnabled ? "Pause Slideshow" : "Start Slideshow")
                    .accessibilityIdentifier("nowPlaying.slideshowToggleButton")

                    Button {
                        controller.showNextPhoto()
                    } label: {
                        Image(systemName: "forward.end")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.canShowNextPhoto)
                    .help("Next photo")
                    .accessibilityLabel("Next Photo")
                    .accessibilityIdentifier("nowPlaying.slideshowNextButton")

                    Spacer(minLength: 8)

                    Stepper(
                        value: Binding(
                            get: { controller.photoSlideshow.interval },
                            set: { controller.setPhotoSlideshowInterval($0) }
                        ),
                        in: PhotoSlideshow.minimumInterval...PhotoSlideshow.maximumInterval,
                        step: 1
                    ) {
                        Text(controller.photoSlideshow.intervalLabel)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 34, alignment: .trailing)
                    }
                    .labelsHidden()
                    .accessibilityLabel("Slide duration")
                    .accessibilityIdentifier("nowPlaying.slideshowIntervalStepper")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .accessibilityIdentifier("nowPlaying.slideshowSection")
        }
    }

    private var queueCountLabel: String {
        let entries = controller.visibleQueueEntries
        let total = entries.reduce(0.0) { $0 + ($1.duration ?? 0) }
        if total > 0 {
            return "\(entries.count) · \(UPnPTime.format(total))"
        }
        return "\(entries.count)"
    }

    @ViewBuilder
    private var queueSection: some View {
        if !controller.visibleQueueEntries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Up Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                        .font(.headline)
                    Spacer()
                    Text(queueCountLabel)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Button { controller.shuffleQueue() } label: {
                        Image(systemName: "shuffle")
                    }
                    .buttonStyle(.plain)
                    .help("Shuffle queue")
                    Button { controller.toggleRepeatOne() } label: {
                        Image(systemName: "repeat.1")
                    }
                    .foregroundStyle(controller.upNext.repeatOneEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .buttonStyle(.plain)
                    .help(controller.upNext.repeatOneEnabled ? "Repeat One: On" : "Repeat One: Off")
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            queueSearchActive.toggle()
                            if !queueSearchActive { queueSearch = "" }
                        }
                    } label: {
                        Image(systemName: queueSearchActive ? "magnifyingglass.circle.fill" : "magnifyingglass")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(queueSearchActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .help(queueSearchActive ? "Close search" : "Search queue")
                    Menu {
                        Button {
                            saveQueueName = ""
                            showSaveQueueAlert = true
                        } label: {
                            Label("Save to Playlist Library…", systemImage: "bookmark.badge.plus")
                        }
                        .disabled(!controller.playbackQueue.entries.contains {
                            if case .remoteURL = $0.source { return true }
                            return false
                        })
                        Button {
                            exportQueueAsM3U()
                        } label: {
                            Label("Export as M3U…", systemImage: "square.and.arrow.up")
                        }
                        .disabled(controller.visibleQueueEntries.isEmpty)
                        Divider()
                        Button("Sort: Name A→Z") { controller.sortQueue(by: .nameAsc) }
                        Button("Sort: Name Z→A") { controller.sortQueue(by: .nameDesc) }
                        Button("Reverse Order") { controller.reverseQueue() }
                        Divider()
                        Button("Remove Duplicates") { controller.removeDuplicatesFromQueue() }
                        Button("Clear All", role: .destructive) { showClearQueueConfirm = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Queue actions")
                    .accessibilityIdentifier("nowPlaying.queueActionsMenu")
                }

                if queueSearchActive {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                        TextField("Search queue", text: $queueSearch)
                            .textFieldStyle(.plain)
                            .font(.callout)
                        if !queueSearch.isEmpty {
                            Button { queueSearch = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color(nsColor: .controlBackgroundColor).opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                let displayedEntries: [PlaybackQueueEntry] = queueSearch.isEmpty
                    ? controller.visibleQueueEntries
                    : controller.visibleQueueEntries.filter {
                        $0.displayTitle.localizedCaseInsensitiveContains(queueSearch)
                    }

                List {
                    ForEach(displayedEntries) { entry in
                        QueueEntryRow(entry: entry, controller: controller)
                            .accessibilityIdentifier("nowPlaying.upNextRow.\(entry.id.uuidString)")
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    controller.removeQueuedItem(entry.id)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                    }
                    .onMove { from, to in
                        if queueSearch.isEmpty { controller.moveQueueItem(from: from, to: to) }
                    }
                }
                .listStyle(.plain)
                .frame(minHeight: 44, maxHeight: CGFloat(displayedEntries.count) * 44)
                .overlay {
                    if queueSearchActive && !queueSearch.isEmpty && displayedEntries.isEmpty {
                        Text("No matches")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .accessibilityIdentifier("nowPlaying.upNextSection")
        }
    }

    private var jamSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { controller.jamEnabled },
                set: { controller.setJamEnabled($0) }
            )) {
                Label("Jam — let others add to Up Next", systemImage: "person.2.wave.2")
                    .font(.headline)
            }
            .accessibilityIdentifier("nowPlaying.jamToggle")

            if controller.jamEnabled {
                if let join = controller.jamJoinURL {
                    HStack(alignment: .top, spacing: 10) {
                        JamQRCodeView(url: join)
                            .frame(width: 80, height: 80)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Scan or open on this Wi-Fi:")
                                .font(.caption).foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Text(join.absoluteString)
                                    .font(.caption2).foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .accessibilityIdentifier("nowPlaying.jamJoinURL")
                                Button {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(join.absoluteString, forType: .string)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.caption2)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Copy join URL")
                            }
                            Text("Enter code **\(controller.jamCode)** to add links.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("nowPlaying.jamCode")
                } else {
                    Text("Session code \(controller.jamCode) — start casting to share the join link.")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("nowPlaying.jamCode")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityIdentifier("nowPlaying.jamSection")
    }

    private var autocastSection: some View {
        Toggle(isOn: Binding(
            get: { controller.autocastEnabled },
            set: { controller.autocastEnabled = $0 }
        )) {
            Label("Autocast — resume when this renderer returns", systemImage: "arrow.clockwise.circle")
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
        .accessibilityIdentifier("nowPlaying.autocastToggle")
    }

    private var subtitleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("Subtitles", systemImage: "captions.bubble")
                    .font(.headline)
                Spacer()
                if !controller.subtitleSearchQuery.isEmpty {
                    Button {
                        Task { await controller.searchOpenSubtitles(query: controller.subtitleSearchQuery) }
                    } label: {
                        Label(controller.subtitleSearchHasRun ? "Search Again" : "Search", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.bordered)
                    .disabled(controller.isSearchingSubtitles)
                    .accessibilityIdentifier("nowPlaying.subtitles.searchButton")
                }
                Button {
                    showSubtitleSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.bordered)
                .help("Subtitle settings")
                .accessibilityIdentifier("nowPlaying.subtitles.settingsButton")
            }

            if !controller.subtitleSearchQuery.isEmpty {
                Text("From video name: \(controller.subtitleSearchQuery)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .accessibilityIdentifier("nowPlaying.subtitleQuery")
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    subtitleLoadControls
                }
                subtitleStatusLabels
            }

            switch subtitleSectionState {
            case .searching(let query):
                ProgressView("Searching \(query)")
                    .frame(maxWidth: .infinity, alignment: .leading)
            case .loading:
                ProgressView("Loading subtitle")
                    .frame(maxWidth: .infinity, alignment: .leading)
            case .loadError(let error):
                RecoveryNotice(
                    suggestion: RecoverySuggestion.make(from: error, context: .subtitleLoad),
                    onAction: handleSubtitleRecovery
                )
            case .searchError(let error):
                RecoveryNotice(
                    suggestion: RecoverySuggestion.make(from: error, context: .subtitleSearch),
                    onAction: handleSubtitleRecovery
                )
            case .empty(let message):
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            case .results:
                VStack(spacing: 10) {
                    let visibleResults = showAllSubtitleResults
                        ? controller.subtitleResults
                        : Array(controller.subtitleResults.prefix(6))
                    ForEach(Array(visibleResults.enumerated()), id: \.element.id) { index, subtitle in
                        SubtitleResultRow(
                            rank: index + 1,
                            subtitle: subtitle,
                            isLoading: controller.loadingSubtitleID == subtitle.id,
                            canLoad: !controller.nowCastingTitle.isEmpty && !controller.isLoadingSubtitle,
                            onLoad: {
                                Task { await controller.downloadAndLoadSubtitle(subtitle) }
                            }
                        )
                    }
                    if !showAllSubtitleResults && controller.subtitleResults.count > 6 {
                        Button("Show \(controller.subtitleResults.count - 6) More…") {
                            showAllSubtitleResults = true
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                        .font(.callout)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityIdentifier("nowPlaying.subtitleSection")
    }

    private var castButton: some View {
        Button {
            showFilePicker = true
        } label: {
            Label(
                controller.nowCastingTitle.isEmpty ? "Choose Photos, Video, or Music" : "Add Photos or Files",
                systemImage: "square.and.arrow.up.on.square"
            )
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .accessibilityIdentifier("nowPlaying.addLocalFileButton")
    }

    private var subtitleContentTypes: [UTType] {
        [
            UTType(filenameExtension: "srt"),
            UTType(filenameExtension: "vtt"),
            .plainText,
        ].compactMap { $0 }
    }

    @ViewBuilder
    private var subtitleLoadControls: some View {
        if let best = controller.bestSubtitleResult {
            Button {
                Task { await controller.downloadAndLoadSubtitle(best) }
            } label: {
                Label(SubtitleCopy.useBestMatch, systemImage: "arrow.down.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(best.fileID == nil || controller.nowCastingTitle.isEmpty || controller.isLoadingSubtitle)
            .accessibilityIdentifier("nowPlaying.subtitles.useBestMatchButton")
        }

        Button {
            showSubtitleFilePicker = true
        } label: {
            Label(SubtitleCopy.chooseSubtitleFile, systemImage: "text.badge.checkmark")
        }
        .buttonStyle(.bordered)
        .disabled(controller.nowCastingTitle.isEmpty || controller.isLoadingSubtitle)
        .accessibilityIdentifier("nowPlaying.subtitles.chooseSubtitleFileButton")
    }

    @ViewBuilder
    private var subtitleStatusLabels: some View {
        if let loadedSubtitleName = controller.loadedSubtitleName {
            Text(loadedSubtitleName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            subtitleOffsetStepper
        }
        if let quota = controller.openSubtitlesQuotaMessage {
            Text(quota)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var subtitleOffsetStepper: some View {
        HStack(spacing: 6) {
            Text("Offset:")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("−0.5 s") { controller.subtitleOffset -= 0.5 }
                .font(.caption)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            Text(offsetLabel)
                .font(.caption.monospacedDigit())
                .foregroundStyle(controller.subtitleOffset == 0 ? .secondary : .primary)
                .frame(minWidth: 40, alignment: .center)
            Button("+0.5 s") { controller.subtitleOffset += 0.5 }
                .font(.caption)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            if controller.subtitleOffset != 0 {
                Button("Reset") { controller.subtitleOffset = 0 }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                Button("Apply") { controller.reapplySubtitleWithCurrentOffset() }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .accessibilityIdentifier("nowPlaying.subtitleOffset")
    }

    private var offsetLabel: String {
        let o = controller.subtitleOffset
        let s = o >= 0 ? "+" : ""
        return "\(s)\(String(format: "%.1f", o))s"
    }

    private var subtitleSectionState: SubtitleSectionState {
        SubtitleSectionState.resolve(
            isSearching: controller.isSearchingSubtitles,
            isLoading: controller.isLoadingSubtitle,
            loadError: controller.subtitleLoadError,
            searchError: controller.subtitleSearchError,
            hasResults: !controller.subtitleResults.isEmpty,
            query: controller.subtitleSearchQuery,
            hasRun: controller.subtitleSearchHasRun
        )
    }

    private func handleSubtitleRecovery(_ action: RecoverySuggestion.Action) {
        subtitleRecoveryRouter(action)
    }

    private var subtitleRecoveryRouter: RecoveryActionRouter {
        RecoveryActionRouter(
            fallback: { showSubtitleSettings = true },
            handlers: [
                .openSubtitleSettings: { showSubtitleSettings = true },
                .loadLocalSubtitle: { showSubtitleFilePicker = true },
                .retry: { searchSubtitlesAgainIfPossible() },
                .searchAgain: { searchSubtitlesAgainIfPossible() },
                .resumePlayback: { Task { await controller.resumePlayback() } },
            ]
        )
    }

    private func searchSubtitlesAgainIfPossible() {
        let query = controller.subtitleSearchQuery
        if !query.isEmpty {
            Task { await controller.searchOpenSubtitles(query: query) }
        }
    }

    private func exportQueueAsM3U() {
        let entries = controller.visibleQueueEntries
        guard !entries.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "Export Queue as Playlist"
        panel.nameFieldStringValue = "WallCast Queue.m3u"
        panel.allowedContentTypes = [.init(filenameExtension: "m3u") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var lines = ["#EXTM3U"]
        for entry in entries {
            if let mediaURL = entry.mediaURL {
                lines.append("#EXTINF:-1,\(entry.title)")
                lines.append(mediaURL.absoluteString)
            }
        }
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

private struct SubtitleResultRow: View {
    let rank: Int
    let subtitle: OpenSubtitlesSubtitle
    let isLoading: Bool
    let canLoad: Bool
    let onLoad: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 3) {
                Text("#\(rank)")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: subtitle.moviehashMatch ? "checkmark.seal.fill" : "captions.bubble")
                    .foregroundStyle(subtitle.moviehashMatch ? Color.green : Color.accentColor)
            }
            .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(subtitle.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(subtitle.language.uppercased())
                    Text("\(subtitle.downloadCount) downloads")
                    if subtitle.ratings > 0 {
                        Text(String(format: "%.1f rating", subtitle.ratings))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if !badgedLabels.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            badges
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            badges
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            Button(action: onLoad) {
                Label(isLoading ? "Loading" : "Load", systemImage: isLoading ? "hourglass" : "arrow.down.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(subtitle.fileID == nil || isLoading || !canLoad)
            .help("Download and load")
            .accessibilityIdentifier("nowPlaying.subtitleResult.load.\(rank)")
            if let webpageURL = subtitle.webpageURL {
                Link(destination: webpageURL) {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("nowPlaying.subtitleResult.link.\(rank)")
            }
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("nowPlaying.subtitleResult.\(rank)")
    }

    private var badgedLabels: [String] {
        rank == 1 ? ["Best Match"] + subtitle.qualityLabels : subtitle.qualityLabels
    }

    private var badges: some View {
        ForEach(badgedLabels, id: \.self) { label in
            Text(label)
                .font(.caption2)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.tertiary.opacity(0.18), in: Capsule())
        }
    }
}

private struct SubtitleSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var controller: CastController

    @State private var apiKey = ""
    @State private var username = ""
    @State private var password = ""
    @State private var languages = "en"
    @State private var includeAutoSearch = true
    @State private var includeHearingImpaired = true
    @State private var includeMachineTranslated = false

    var body: some View {
        NavigationStack {
            Form {
                Section("OpenSubtitles") {
                    SecureField("API Key", text: $apiKey)
                        .accessibilityIdentifier("subtitleSettings.apiKeyField")
                    TextField("Username", text: $username)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityIdentifier("subtitleSettings.usernameField")
                    SecureField("Password", text: $password)
                        .accessibilityIdentifier("subtitleSettings.passwordField")
                    TextField("Languages", text: $languages)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityIdentifier("subtitleSettings.languagesField")
                    Link("Get API Key", destination: URL(string: "https://www.opensubtitles.com/consumers")!)
                        .accessibilityIdentifier("subtitleSettings.apiKeyLink")
                }
                Section("Filters") {
                    Toggle(SubtitleCopy.searchFromVideoName, isOn: $includeAutoSearch)
                    Toggle(SubtitleCopy.includeHearingImpaired, isOn: $includeHearingImpaired)
                    Toggle(SubtitleCopy.includeMachineTranslated, isOn: $includeMachineTranslated)
                }
            }
            .navigationTitle("Subtitles")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let settings = OpenSubtitlesSettings(
                            apiKey: apiKey,
                            username: username,
                            languages: languages,
                            autoSearchFilenames: includeAutoSearch,
                            includeHearingImpaired: includeHearingImpaired,
                            includeMachineTranslated: includeMachineTranslated
                        )
                        controller.updateOpenSubtitlesSettings(settings, password: password)
                        let query = controller.subtitleSearchQuery
                        dismiss()
                        if !query.isEmpty {
                            Task { await controller.searchOpenSubtitles(query: query) }
                        }
                    }
                }
            }
        }
        .onAppear {
            let settings = controller.openSubtitlesSettings
            apiKey = settings.apiKey
            username = settings.username
            password = controller.openSubtitlesPassword
            languages = settings.languages
            includeAutoSearch = settings.autoSearchFilenames
            includeHearingImpaired = settings.includeHearingImpaired
            includeMachineTranslated = settings.includeMachineTranslated
        }
    }
}

// MARK: - Sleep timer label

/// Displays the moon icon; when a timer is active it shows the remaining minutes
/// using a TimelineView so the countdown updates each minute automatically.
private struct SleepTimerLabel: View {
    let endDate: Date?

    var body: some View {
        if let end = endDate {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                let mins = max(1, Int(end.timeIntervalSinceNow / 60) + 1)
                Label("\(mins)m", systemImage: "moon.zzz.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.tint)
            }
        } else {
            Image(systemName: "moon.zzz")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Jam QR code

/// Renders a QR code for the given URL using CoreImage.
/// Guests scan it with any phone camera to open the jam page.
private struct JamQRCodeView: View {
    let url: URL

    var body: some View {
        if let img = qrImage(from: url.absoluteString) {
            img
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("QR code for jam link")
        } else {
            Color.secondary.opacity(0.2)
        }
    }

    private func qrImage(from string: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let ciImage = filter.outputImage else { return nil }
        // Scale up from the ~33×33 native pixel output.
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return Image(cgImage, scale: 1.0, label: Text("QR code"))
    }
}

/// A single row in the Up Next queue.
// MARK: - M3U export (private)
/// - Double-click (or right-click → Play Now) jumps to this entry immediately.
/// - Hovering morphs the icon to a play chevron and reveals the remove button.
/// - Drag reorder is handled by the parent List's .onMove.
private struct QueueEntryRow: View {
    let entry: PlaybackQueueEntry
    @ObservedObject var controller: CastController
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                let serverArtURL: URL? = {
                    if case .serverItem(let item) = entry.source { return item.artworkURL }
                    return nil
                }()
                if !isHovered, let thumb = controller.videoThumbnails[entry.id] {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 36, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                } else if !isHovered, let artURL = serverArtURL {
                    AsyncImage(url: artURL) { phase in
                        if let img = phase.image {
                            img.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: entry.systemImage).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 36, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                } else {
                    Image(systemName: isHovered ? "play.fill" : entry.systemImage)
                        .foregroundStyle(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
            }
            .frame(width: 36)
            .animation(.easeInOut(duration: 0.12), value: isHovered)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.displayTitle)
                    .font(.subheadline)
                    .lineLimit(1)
                if let dur = entry.duration {
                    Text(Duration.seconds(dur).formatted(.time(pattern: .minuteSecond)))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if isHovered {
                Button {
                    controller.removeQueuedItem(entry.id)
                } label: {
                    Image(systemName: "minus.circle")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove from queue")
                .transition(.opacity.animation(.easeInOut(duration: 0.1)))
            }
        }
        .overlay(alignment: .bottom) {
            if controller.upNext.current?.id == entry.id,
               controller.playback.duration > 0 {
                let frac = CGFloat(min(1.0, controller.playback.position / controller.playback.duration))
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.55))
                        .frame(width: geo.size.width * frac, height: 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 2)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) {
            controller.playQueueEntry(entry.id)
        }
        .contextMenu {
            Button {
                controller.playQueueEntry(entry.id)
            } label: {
                Label("Play Now", systemImage: "play.fill")
            }
            Button {
                controller.moveQueueEntryToTop(entry.id)
            } label: {
                Label("Move to Top", systemImage: "arrow.up.to.line")
            }
            if case .localFile(let url) = entry.source {
                Divider()
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
            }
            Divider()
            Button(role: .destructive) {
                controller.removeQueuedItem(entry.id)
            } label: {
                Label("Remove from Queue", systemImage: "minus.circle")
            }
        }
        .help("Double-click to play now")
    }
}
