//  RemoteMediaTests.swift
//  WallCastTests
//  MIT License
//
//  Remote media links as cast sources: URL validation, the renderer-facing
//  descriptor, and queue-entry media-kind inference.

import XCTest
@testable import WallCast

final class RemoteMediaURLTests: XCTestCase {
    func testAcceptsHTTPAndHTTPSLinksWithAHost() {
        XCTAssertEqual(RemoteMediaURL.parse("https://example.com/clip.mp4")?.absoluteString, "https://example.com/clip.mp4")
        XCTAssertEqual(RemoteMediaURL.parse("  http://10.0.0.5:8080/live.m3u8 ")?.absoluteString, "http://10.0.0.5:8080/live.m3u8")
    }

    func testRejectsNonStreamableOrMalformedInput() {
        XCTAssertNil(RemoteMediaURL.parse(""))
        XCTAssertNil(RemoteMediaURL.parse("not a url"))
        XCTAssertNil(RemoteMediaURL.parse("ftp://example.com/x.mp4"))
        XCTAssertNil(RemoteMediaURL.parse("file:///tmp/x.mp4"))
        XCTAssertNil(RemoteMediaURL.parse("https:///no-host.mp4"))
    }
}

final class RemoteMediaDescriptorTests: XCTestCase {
    func testDirectLinkDescriptorUsesTheURLAndMime() {
        let descriptor = MediaResourceDescriptor(remoteURL: URL(string: "https://host.tv/movies/Clip.mp4")!)
        XCTAssertEqual(descriptor.uri, "https://host.tv/movies/Clip.mp4")
        XCTAssertEqual(descriptor.mimeType, "video/mp4")
        XCTAssertEqual(descriptor.title, "Clip")
        XCTAssertEqual(descriptor.upnpClass, "object.item.videoItem")
    }

    func testHLSStreamDescriptorUsesPlaylistMime() {
        let descriptor = MediaResourceDescriptor(remoteURL: URL(string: "https://host.tv/live/stream.m3u8")!)
        XCTAssertEqual(descriptor.mimeType, "application/vnd.apple.mpegurl")
        XCTAssertEqual(descriptor.upnpClass, "object.item.videoItem")
    }

    func testTitleFallsBackToHostWhenNoFilename() {
        XCTAssertEqual(
            MediaResourceDescriptor.title(forRemoteURL: URL(string: "https://kick.com/")!),
            "kick.com"
        )
    }
}

final class RemoteMediaQueueEntryTests: XCTestCase {
    private func kind(_ link: String) -> PlaybackQueueEntry.MediaKind {
        PlaybackQueueEntry(remoteURL: URL(string: link)!).mediaKind
    }

    func testRemoteVideoAndStreamsAreVideoKind() {
        XCTAssertEqual(kind("https://h/x.mp4"), .video)
        XCTAssertEqual(kind("https://h/live.m3u8"), .video)
        XCTAssertEqual(kind("https://kick.com/live"), .video) // no extension -> video
    }

    func testRemoteAudioIsAudioKind() {
        XCTAssertEqual(kind("https://h/song.mp3"), .audio)
    }
}
