//  SlideshowDeckTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class SlideshowDeckTests: XCTestCase {
    func testDeckInitializesAtFirstPhotoWithCountAndUpcomingOrder() {
        var slideshow = PhotoSlideshow()
        let first = photo("wall-1.jpg")
        let second = photo("wall-2.jpg")
        let third = photo("wall-3.jpg")

        slideshow.configureForSelection(starting: first, upcoming: [second, third])

        XCTAssertTrue(slideshow.isEnabled)
        XCTAssertTrue(slideshow.hasDeck)
        XCTAssertEqual(slideshow.currentIndex, 0)
        XCTAssertEqual(slideshow.currentEntry, first)
        XCTAssertEqual(slideshow.positionLabel, "Photo 1 of 3")
        XCTAssertEqual(slideshow.upcomingEntries(looping: false), [second, third])
    }

    func testDeckMovesNextAndPreviousWithoutRenderer() {
        var slideshow = configuredDeck()

        XCTAssertEqual(slideshow.moveNext(looping: false), photo("wall-2.jpg"))
        XCTAssertEqual(slideshow.positionLabel, "Photo 2 of 3")
        XCTAssertEqual(slideshow.movePrevious(looping: false), photo("wall-1.jpg"))
        XCTAssertEqual(slideshow.positionLabel, "Photo 1 of 3")
    }

    func testDeckDoesNotMovePastEdgesWhenLoopIsOff() {
        var slideshow = configuredDeck()

        XCTAssertNil(slideshow.movePrevious(looping: false))
        XCTAssertEqual(slideshow.currentEntry, photo("wall-1.jpg"))

        XCTAssertEqual(slideshow.moveNext(looping: false), photo("wall-2.jpg"))
        XCTAssertEqual(slideshow.moveNext(looping: false), photo("wall-3.jpg"))
        XCTAssertNil(slideshow.moveNext(looping: false))
        XCTAssertFalse(slideshow.isEnabled)
        XCTAssertEqual(slideshow.currentEntry, photo("wall-3.jpg"))
    }

    func testDeckWrapsWhenLoopIsOn() {
        var slideshow = configuredDeck()

        XCTAssertEqual(slideshow.movePrevious(looping: true), photo("wall-3.jpg"))
        XCTAssertEqual(slideshow.positionLabel, "Photo 3 of 3")
        XCTAssertEqual(slideshow.moveNext(looping: true), photo("wall-1.jpg"))
        XCTAssertEqual(slideshow.positionLabel, "Photo 1 of 3")
    }

    func testDeckRefusesMixedMediaSelections() {
        var slideshow = PhotoSlideshow()

        slideshow.configureForSelection(
            starting: photo("wall-1.jpg"),
            upcoming: [video("clip.mp4"), photo("wall-2.jpg")]
        )

        XCTAssertFalse(slideshow.isEnabled)
        XCTAssertFalse(slideshow.hasDeck)
        XCTAssertNil(slideshow.currentEntry)
        XCTAssertTrue(slideshow.entries.isEmpty)
    }

    func testDeckRecomputesCountAfterRemovingUpcomingPhoto() {
        var slideshow = configuredDeck()

        slideshow.remove(id: photo("wall-2.jpg").id)

        XCTAssertEqual(slideshow.currentEntry, photo("wall-1.jpg"))
        XCTAssertEqual(slideshow.positionLabel, "Photo 1 of 2")
        XCTAssertEqual(slideshow.upcomingEntries(looping: false), [photo("wall-3.jpg")])
    }

    func testDeckDisablesNavigationForSinglePhoto() {
        var slideshow = PhotoSlideshow()

        slideshow.appendIfAllPhotos([photo("wall-1.jpg")])

        XCTAssertFalse(slideshow.isEnabled)
        XCTAssertFalse(slideshow.canMovePrevious(looping: false))
        XCTAssertFalse(slideshow.canMoveNext(looping: false))
        XCTAssertFalse(slideshow.canMovePrevious(looping: true))
        XCTAssertFalse(slideshow.canMoveNext(looping: true))
    }

    private func configuredDeck() -> PhotoSlideshow {
        var slideshow = PhotoSlideshow()
        slideshow.configureForSelection(
            starting: photo("wall-1.jpg"),
            upcoming: [photo("wall-2.jpg"), photo("wall-3.jpg")]
        )
        return slideshow
    }

    private func photo(_ fileName: String) -> PlaybackQueueEntry {
        PlaybackQueueEntry(
            id: stableID(fileName),
            localFile: URL(fileURLWithPath: "/tmp/\(fileName)")
        )
    }

    private func video(_ fileName: String) -> PlaybackQueueEntry {
        PlaybackQueueEntry(
            id: stableID(fileName),
            localFile: URL(fileURLWithPath: "/tmp/\(fileName)")
        )
    }

    private func stableID(_ text: String) -> UUID {
        let stableID = text.utf8.reduce(0) { ($0 + Int($1)) % 1_000_000_000_000 }
        return UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", stableID))")!
    }
}
