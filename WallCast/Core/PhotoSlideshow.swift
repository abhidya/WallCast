//  PhotoSlideshow.swift
//  WallCast
//  MIT License

import Foundation

struct PhotoSlideshow: Equatable, Codable {
    static let defaultInterval: TimeInterval = 8
    static let minimumInterval: TimeInterval = 3
    static let maximumInterval: TimeInterval = 60

    private(set) var isEnabled = false
    private(set) var interval: TimeInterval = defaultInterval
    private(set) var entries: [PlaybackQueueEntry] = []
    private(set) var currentIndex: Int?

    var intervalLabel: String {
        "\(Int(interval.rounded()))s"
    }

    var hasDeck: Bool {
        currentIndex != nil && !entries.isEmpty
    }

    var currentEntry: PlaybackQueueEntry? {
        guard let currentIndex, entries.indices.contains(currentIndex) else { return nil }
        return entries[currentIndex]
    }

    var positionLabel: String? {
        guard let currentIndex, !entries.isEmpty else { return nil }
        return "Photo \(currentIndex + 1) of \(entries.count)"
    }

    var deckEntryIDs: Set<PlaybackQueueEntry.ID> {
        Set(entries.map(\.id))
    }

    mutating func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    mutating func setInterval(_ seconds: TimeInterval) {
        interval = min(Self.maximumInterval, max(Self.minimumInterval, seconds.rounded()))
    }

    mutating func configureForSelection(starting entry: PlaybackQueueEntry, upcoming: [PlaybackQueueEntry]) {
        isEnabled = Self.shouldAutoStart(starting: entry, upcoming: upcoming)
        if isEnabled {
            entries = [entry] + upcoming
            currentIndex = 0
        } else {
            entries = []
            currentIndex = nil
        }
    }

    mutating func stop() {
        isEnabled = false
    }

    mutating func resetDeck() {
        isEnabled = false
        entries = []
        currentIndex = nil
    }

    mutating func appendIfAllPhotos(_ newEntries: [PlaybackQueueEntry]) {
        guard !newEntries.isEmpty, newEntries.allSatisfy({ $0.mediaKind == .image }) else { return }
        entries.append(contentsOf: newEntries)
        if currentIndex == nil, !entries.isEmpty {
            currentIndex = 0
        }
        if entries.count > 1 {
            isEnabled = true
        }
    }

    mutating func setCurrent(_ entry: PlaybackQueueEntry) {
        guard entry.mediaKind == .image,
              let index = entries.firstIndex(where: { $0.id == entry.id }) else {
            return
        }
        currentIndex = index
    }

    mutating func remove(id: PlaybackQueueEntry.ID) {
        guard let removedIndex = entries.firstIndex(where: { $0.id == id }) else { return }
        entries.remove(at: removedIndex)

        guard let index = currentIndex else { return }
        if entries.isEmpty {
            currentIndex = nil
            isEnabled = false
        } else if removedIndex < index {
            currentIndex = max(0, index - 1)
        } else if removedIndex == index {
            currentIndex = min(index, entries.count - 1)
        }
    }

    func canMovePrevious(looping: Bool) -> Bool {
        guard let currentIndex, entries.count > 1 else { return false }
        return looping || currentIndex > 0
    }

    func canMoveNext(looping: Bool) -> Bool {
        guard let currentIndex, entries.count > 1 else { return false }
        return looping || currentIndex < entries.count - 1
    }

    mutating func movePrevious(looping: Bool) -> PlaybackQueueEntry? {
        guard canMovePrevious(looping: looping), let index = currentIndex else { return nil }
        currentIndex = index > 0 ? index - 1 : entries.count - 1
        return currentEntry
    }

    mutating func moveNext(looping: Bool) -> PlaybackQueueEntry? {
        guard canMoveNext(looping: looping), let index = currentIndex else {
            isEnabled = false
            return nil
        }
        currentIndex = index < entries.count - 1 ? index + 1 : 0
        return currentEntry
    }

    func upcomingEntries(looping: Bool) -> [PlaybackQueueEntry] {
        guard let currentIndex, !entries.isEmpty else { return [] }
        let afterCurrent = entries.dropFirst(currentIndex + 1)
        guard looping else { return Array(afterCurrent) }
        return Array(afterCurrent) + Array(entries.prefix(currentIndex))
    }

    static func shouldAutoStart(starting entry: PlaybackQueueEntry, upcoming: [PlaybackQueueEntry]) -> Bool {
        entry.mediaKind == .image && !upcoming.isEmpty && upcoming.allSatisfy { $0.mediaKind == .image }
    }
}
