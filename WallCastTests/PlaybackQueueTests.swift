//  PlaybackQueueTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class PlaybackQueueTests: XCTestCase {
    func testLocalEntriesUseReadableTitlesAndMediaIcons() {
        let video = PlaybackQueueEntry(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            localFile: URL(fileURLWithPath: "/tmp/The.Show.S01E02.mp4")
        )
        let audio = PlaybackQueueEntry(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            localFile: URL(fileURLWithPath: "/tmp/song.flac")
        )
        let photo = PlaybackQueueEntry(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            localFile: URL(fileURLWithPath: "/tmp/wall.png")
        )

        XCTAssertEqual(video.title, "The.Show.S01E02")
        XCTAssertEqual(video.systemImage, "film")
        XCTAssertEqual(video.mediaKind, .video)
        XCTAssertEqual(audio.systemImage, "music.note")
        XCTAssertEqual(audio.mediaKind, .audio)
        XCTAssertEqual(photo.systemImage, "photo")
        XCTAssertEqual(photo.mediaKind, .image)
    }

    func testServerEntriesPreferProtocolInfoForMediaKind() {
        let photo = PlaybackQueueEntry(serverItem: MediaItem(
            id: "photo",
            parentID: "0",
            title: "Vacation",
            isContainer: false,
            resourceURL: URL(string: "http://127.0.0.1/photo"),
            protocolInfo: "http-get:*:image/jpeg:*",
            upnpClass: "object.item"
        ))

        XCTAssertEqual(photo.mediaKind, .image)
        XCTAssertEqual(photo.systemImage, "photo")
    }

    func testAdvanceConsumesQueuedItemsWhenLoopIsOff() {
        var queue = PlaybackQueue()
        let first = entry("first")
        let second = entry("second")
        queue.enqueue(first)
        queue.enqueue(second)

        XCTAssertEqual(queue.advance(after: nil), first)
        XCTAssertEqual(queue.entries, [second])
        XCTAssertEqual(queue.advance(after: first), second)
        XCTAssertTrue(queue.isEmpty)
        XCTAssertNil(queue.advance(after: second))
    }

    func testLoopMovesCurrentToBackAndContinuesWithNextItem() {
        var queue = PlaybackQueue()
        queue.isLooping = true
        let current = entry("current")
        let next = entry("next")
        queue.enqueue(next)

        XCTAssertEqual(queue.advance(after: current), next)
        XCTAssertEqual(queue.entries, [current])
        XCTAssertEqual(queue.advance(after: next), current)
        XCTAssertEqual(queue.entries, [next])
    }

    func testLoopReplaysSingleCurrentItemWhenQueueIsEmpty() {
        var queue = PlaybackQueue()
        queue.isLooping = true
        let current = entry("current")

        XCTAssertEqual(queue.advance(after: current), current)
        XCTAssertTrue(queue.isEmpty)
    }

    func testRemoveAndClearOnlyAffectUpcomingItems() {
        var queue = PlaybackQueue()
        let first = entry("first")
        let second = entry("second")
        queue.enqueue(contentsOf: [first, second])

        queue.remove(id: first.id)
        XCTAssertEqual(queue.entries, [second])

        queue.clear()
        XCTAssertTrue(queue.isEmpty)
    }

    func testPhotoSlideshowAutoStartsOnlyForImageBatches() {
        let current = local("wall-1.jpg")
        let next = local("wall-2.png")
        let video = local("clip.mp4")

        XCTAssertTrue(PhotoSlideshow.shouldAutoStart(starting: current, upcoming: [next]))
        XCTAssertFalse(PhotoSlideshow.shouldAutoStart(starting: current, upcoming: []))
        XCTAssertFalse(PhotoSlideshow.shouldAutoStart(starting: current, upcoming: [video]))
        XCTAssertFalse(PhotoSlideshow.shouldAutoStart(starting: video, upcoming: [next]))
    }

    func testPhotoSlideshowIntervalIsClampedAndRounded() {
        var slideshow = PhotoSlideshow()

        slideshow.setInterval(1.2)
        XCTAssertEqual(slideshow.interval, PhotoSlideshow.minimumInterval)
        slideshow.setInterval(19.6)
        XCTAssertEqual(slideshow.interval, 20)
        slideshow.setInterval(999)
        XCTAssertEqual(slideshow.interval, PhotoSlideshow.maximumInterval)
        XCTAssertEqual(slideshow.intervalLabel, "60s")
    }

    private func entry(_ title: String) -> PlaybackQueueEntry {
        let stableID = title.utf8.reduce(0) { ($0 + Int($1)) % 1_000_000_000_000 }
        return PlaybackQueueEntry(
            id: UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", stableID))")!,
            serverItem: MediaItem(
                id: title,
                parentID: "0",
                title: title,
                isContainer: false,
                resourceURL: URL(string: "http://127.0.0.1/\(title).mp4"),
                protocolInfo: "http-get:*:video/mp4:*",
                upnpClass: "object.item.videoItem"
            )
        )
    }

    private func local(_ fileName: String) -> PlaybackQueueEntry {
        PlaybackQueueEntry(localFile: URL(fileURLWithPath: "/tmp/\(fileName)"))
    }
}
