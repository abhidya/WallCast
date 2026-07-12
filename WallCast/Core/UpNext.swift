//  UpNext.swift
//  WallCast
//  MIT License
//
//  The single owner of "what plays next" (see CONTEXT.md → "Up Next engine").
//  It holds the Up Next queue and the slideshow deck together and reconciles
//  them internally, so callers never hand-sync the two — the controller asks it
//  for the next entry, performs the cast, and reports back via didCast. Pure
//  value type: every progression rule is a mutating method, so the type's
//  interface is the test surface.

import Foundation

struct UpNext: Equatable, Codable {
    enum PhotoDirection: Codable { case previous, next }

    private(set) var queue = PlaybackQueue()
    private(set) var slideshow = PhotoSlideshow()
    private(set) var current: PlaybackQueueEntry?

    private(set) var repeatOneEnabled: Bool = false

    var isLooping: Bool { queue.isLooping }
    var slideshowIsEnabled: Bool { slideshow.isEnabled }
    var slideshowInterval: TimeInterval { slideshow.interval }
    var currentIsImage: Bool { current?.mediaKind == .image }
    /// The first item in the queue (the one that will play after the current item).
    var nextUp: PlaybackQueueEntry? { queue.entries.first }

    // MARK: - Enqueue

    /// Start a fresh local selection: the rest of the picks become Up Next, and
    /// an all-photo selection auto-starts a slideshow deck.
    mutating func beginSelection(first: PlaybackQueueEntry, upcoming: [PlaybackQueueEntry]) {
        queue.enqueue(contentsOf: upcoming)
        slideshow.configureForSelection(starting: first, upcoming: upcoming)
    }

    mutating func enqueue(_ entry: PlaybackQueueEntry) {
        queue.enqueue(entry)
    }

    mutating func enqueue(contentsOf entries: [PlaybackQueueEntry]) {
        queue.enqueue(contentsOf: entries)
    }

    /// Extend the running slideshow deck when the new entries are all photos and
    /// a photo is currently showing. Returns true when the slideshow timer
    /// should be (re)scheduled.
    mutating func appendPhotosIfContinuingDeck(_ entries: [PlaybackQueueEntry]) -> Bool {
        guard current?.mediaKind == .image,
              entries.allSatisfy({ $0.mediaKind == .image }) else {
            return false
        }
        slideshow.appendIfAllPhotos(entries)
        resyncDeck()
        return true
    }

    mutating func setDuration(_ duration: TimeInterval, for id: PlaybackQueueEntry.ID) {
        queue.setDuration(duration, for: id)
    }

    mutating func setTitle(_ title: String, for id: PlaybackQueueEntry.ID) {
        queue.setTitle(title, for: id)
    }

    mutating func remove(id: PlaybackQueueEntry.ID) {
        queue.remove(id: id)
        slideshow.remove(id: id)
        resyncDeck()
    }

    mutating func clear() {
        queue.clear()
        slideshow.resetDeck()
    }

    mutating func moveQueueItem(from source: IndexSet, to destination: Int) {
        queue.move(from: source, to: destination)
    }

    mutating func shuffleQueue() {
        queue.shuffle()
    }

    enum SortOrder { case nameAsc, nameDesc }

    mutating func sortQueue(by order: SortOrder) {
        switch order {
        case .nameAsc:  queue.replaceEntries(queue.entries.sorted { $0.displayTitle.localizedCompare($1.displayTitle) == .orderedAscending })
        case .nameDesc: queue.replaceEntries(queue.entries.sorted { $0.displayTitle.localizedCompare($1.displayTitle) == .orderedDescending })
        }
    }

    mutating func reverseQueue() {
        queue.replaceEntries(queue.entries.reversed())
    }

    mutating func removeDuplicates() {
        var seen = Set<String>()
        var deduped: [PlaybackQueueEntry] = []
        for entry in queue.entries {
            let key: String
            switch entry.source {
            case .remoteURL(let url):     key = "r:\(url.absoluteString)"
            case .localFile(let url):     key = "f:\(url.path)"
            case .serverItem(let item):   key = "s:\(item.id)"
            }
            if seen.insert(key).inserted { deduped.append(entry) }
        }
        queue.replaceEntries(deduped)
    }

    mutating func toggleRepeatOne() {
        repeatOneEnabled.toggle()
        if repeatOneEnabled { queue.isLooping = false }
    }

    // MARK: - Settings

    mutating func setLooping(_ isLooping: Bool) {
        queue.isLooping = isLooping
        resyncDeck()
    }

    mutating func setSlideshowEnabled(_ isEnabled: Bool) {
        slideshow.setEnabled(isEnabled)
    }

    mutating func setSlideshowInterval(_ seconds: TimeInterval) {
        slideshow.setInterval(seconds)
    }

    /// Stop the slideshow when looping is off and no upcoming photos remain.
    /// Returns true when it stopped, so the caller can reschedule the timer.
    mutating func stopSlideshowIfNoUpcomingPhotos() -> Bool {
        guard slideshow.isEnabled,
              !queue.isLooping,
              !queue.entries.contains(where: { $0.mediaKind == .image }) else {
            return false
        }
        slideshow.stop()
        return true
    }

    // MARK: - Cast bookkeeping

    /// Record that `entry` is now casting: it becomes current and the slideshow
    /// deck follows it (or resets for non-photos).
    mutating func didCast(_ entry: PlaybackQueueEntry) {
        current = entry
        if entry.mediaKind != .image {
            slideshow.resetDeck()
        } else {
            slideshow.setCurrent(entry)
        }
    }

    mutating func clearCurrent() {
        current = nil
    }

    mutating func stopAll() {
        slideshow.resetDeck()
        current = nil
    }

    // MARK: - Progression decisions

    /// The next entry after the current one stopped, or nil when Up Next is done.
    mutating func advanceAfterStop() -> PlaybackQueueEntry? {
        queue.advance(after: current)
    }

    /// Jump to an upcoming entry: it becomes the one to cast, and the entries
    /// queued ahead of it are dropped. Returns nil when the id isn't queued.
    mutating func jumpToQueueEntry(id: PlaybackQueueEntry.ID) -> PlaybackQueueEntry? {
        guard let index = queue.entries.firstIndex(where: { $0.id == id }) else { return nil }
        let target = queue.entries[index]
        queue.replaceEntries(Array(queue.entries[(index + 1)...]))
        return target
    }

    /// Advance one slideshow tick. Returns the next entry to cast, or nil when
    /// the slideshow has run out (the caller stops it and reschedules).
    mutating func advanceSlideshow() -> PlaybackQueueEntry? {
        if slideshow.hasDeck {
            return slideshow.moveNext(looping: queue.isLooping)
        }
        guard let next = queue.advance(after: current) else { return nil }
        if next.mediaKind != .image {
            slideshow.stop()
        }
        return next
    }

    mutating func movePhoto(_ direction: PhotoDirection) -> PlaybackQueueEntry? {
        switch direction {
        case .previous: return slideshow.movePrevious(looping: queue.isLooping)
        case .next: return slideshow.moveNext(looping: queue.isLooping)
        }
    }

    mutating func stopSlideshow() {
        slideshow.stop()
    }

    /// Undo a slideshow move when the cast failed: restore the previous photo.
    mutating func revertSlideshow(to entry: PlaybackQueueEntry) {
        slideshow.setCurrent(entry)
        resyncDeck()
    }

    /// Keep the Up Next queue consistent with the slideshow deck — deck photos
    /// not yet shown lead, other queued items follow. Internal to this module so
    /// the queue and deck are never reconciled from outside.
    mutating func resyncDeck() {
        guard slideshow.hasDeck else { return }
        let deckIDs = slideshow.deckEntryIDs
        let nonDeckEntries = queue.entries.filter { !deckIDs.contains($0.id) }
        queue.replaceEntries(slideshow.upcomingEntries(looping: queue.isLooping) + nonDeckEntries)
    }

    /// A persistence-safe snapshot: local file entries without a bookmark are stripped,
    /// bookmarked local files are kept. Current and deck are cleared (user re-starts playback).
    /// Slideshow settings (enabled, interval) are preserved.
    /// Replace queue entries in-place (used when resolving security-scoped bookmarks on restore).
    mutating func restoreEntries(_ entries: [PlaybackQueueEntry]) {
        queue.replaceEntries(entries)
    }

    func queueSnapshot(bookmarkedEntries: Set<UUID> = []) -> UpNext {
        var copy = self
        copy.current = nil
        let persistableEntries = queue.entries.filter {
            if case .localFile = $0.source { return bookmarkedEntries.contains($0.id) }
            return true
        }
        copy.queue.replaceEntries(persistableEntries)
        copy.slideshow.resetDeck()
        return copy
    }
}
