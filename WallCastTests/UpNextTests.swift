//  UpNextTests.swift
//  WallCastTests
//  MIT License
//
//  The Up Next engine (C1) owns the queue + slideshow deck and the progression
//  rules that used to be scattered, untested, across CastController. These tests
//  exercise the engine's interface directly.

import XCTest
@testable import WallCast

final class UpNextTests: XCTestCase {
    private func entry(_ path: String) -> PlaybackQueueEntry {
        PlaybackQueueEntry(localFile: URL(fileURLWithPath: path))
    }

    func testBeginSelectionAutoStartsSlideshowForAllPhotos() {
        var up = UpNext()
        up.beginSelection(first: entry("/tmp/1.png"), upcoming: [entry("/tmp/2.png"), entry("/tmp/3.png")])

        XCTAssertTrue(up.slideshow.isEnabled)
        XCTAssertEqual(up.queue.count, 2)
    }

    func testBeginSelectionDoesNotStartSlideshowForMixedMedia() {
        var up = UpNext()
        up.beginSelection(first: entry("/tmp/1.png"), upcoming: [entry("/tmp/movie.mkv")])

        XCTAssertFalse(up.slideshow.isEnabled)
    }

    func testAdvanceAfterStopReturnsQueuedEntriesInOrder() {
        var up = UpNext()
        let a = entry("/tmp/a.mkv")
        let b = entry("/tmp/b.mkv")
        up.enqueue(a)
        up.enqueue(b)

        XCTAssertEqual(up.advanceAfterStop(), a)
        XCTAssertEqual(up.advanceAfterStop(), b)
        XCTAssertNil(up.advanceAfterStop())
    }

    func testLoopingReplaysCurrentWhenQueueDrains() {
        var up = UpNext()
        let a = entry("/tmp/a.mkv")
        up.setLooping(true)
        up.didCast(a)

        XCTAssertEqual(up.advanceAfterStop(), a)
    }

    func testDidCastVideoResetsTheSlideshowDeck() {
        var up = UpNext()
        up.beginSelection(first: entry("/tmp/1.png"), upcoming: [entry("/tmp/2.png")])
        XCTAssertTrue(up.slideshow.isEnabled)

        up.didCast(entry("/tmp/movie.mkv"))

        XCTAssertFalse(up.slideshow.isEnabled)
        XCTAssertFalse(up.slideshow.hasDeck)
    }

    func testAdvanceSlideshowMovesThroughTheDeck() {
        var up = UpNext()
        let p1 = entry("/tmp/1.png")
        let p2 = entry("/tmp/2.png")
        up.beginSelection(first: p1, upcoming: [p2])
        up.didCast(p1)

        XCTAssertEqual(up.advanceSlideshow(), p2)
    }

    func testRemoveDropsEntryFromBothQueueAndDeck() {
        var up = UpNext()
        let p1 = entry("/tmp/1.png")
        let p2 = entry("/tmp/2.png")
        let p3 = entry("/tmp/3.png")
        up.beginSelection(first: p1, upcoming: [p2, p3])
        up.didCast(p1)

        up.remove(id: p2.id)

        XCTAssertFalse(up.slideshow.deckEntryIDs.contains(p2.id))
        XCTAssertFalse(up.queue.entries.contains { $0.id == p2.id })
    }

    func testStopSlideshowWhenNoUpcomingPhotosAndNotLooping() {
        var up = UpNext()
        let p1 = entry("/tmp/1.png")
        let p2 = entry("/tmp/2.png")
        up.beginSelection(first: p1, upcoming: [p2])
        up.didCast(p1)
        up.remove(id: p2.id)

        XCTAssertTrue(up.stopSlideshowIfNoUpcomingPhotos())
        XCTAssertFalse(up.slideshow.isEnabled)
    }

    func testJumpToQueueEntryDropsItemsAheadOfIt() {
        var up = UpNext()
        let a = entry("/tmp/a.mkv")
        let b = entry("/tmp/b.mkv")
        let c = entry("/tmp/c.mkv")
        up.enqueue(a); up.enqueue(b); up.enqueue(c)

        let jumped = up.jumpToQueueEntry(id: c.id)

        XCTAssertEqual(jumped, c)
        XCTAssertTrue(up.queue.entries.isEmpty)
    }

    func testJumpToQueueEntryKeepsItemsAfterTarget() {
        var up = UpNext()
        let a = entry("/tmp/a.mkv")
        let b = entry("/tmp/b.mkv")
        let c = entry("/tmp/c.mkv")
        up.enqueue(a); up.enqueue(b); up.enqueue(c)

        let jumped = up.jumpToQueueEntry(id: a.id)

        XCTAssertEqual(jumped, a)
        XCTAssertEqual(up.queue.entries, [b, c])
    }

    func testJumpToUnknownEntryReturnsNil() {
        var up = UpNext()
        up.enqueue(entry("/tmp/a.mkv"))
        XCTAssertNil(up.jumpToQueueEntry(id: UUID()))
    }
}
