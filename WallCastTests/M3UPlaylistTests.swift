//  M3UPlaylistTests.swift
//  WallCastTests
//  MIT License
//
//  M3U/IPTV playlist import: the pure parser, and that pasting playlist text
//  into Cast-a-Link enqueues every channel.

import XCTest
@testable import WallCast

final class M3UPlaylistTests: XCTestCase {
    func testParsesExtInfTitlesURLsAndGroupTitle() {
        let text = """
        #EXTM3U
        #EXTINF:-1 tvg-id="n1" group-title="News",News One
        http://host.tv/news.m3u8
        #EXTINF:-1,Sports HD
        https://host.tv/sports.m3u8
        """
        XCTAssertEqual(M3UPlaylist.parse(text), [
            .init(title: "News One", url: URL(string: "http://host.tv/news.m3u8")!, groupTitle: "News"),
            .init(title: "Sports HD", url: URL(string: "https://host.tv/sports.m3u8")!),
        ])
    }

    func testGroupTitleAttributeExtraction() {
        let withGroup = #"#EXTINF:-1 tvg-id="espn" group-title="Sports" tvg-logo="http://x/logo.png",ESPN HD"#
        XCTAssertEqual(M3UPlaylist.attribute("group-title", fromExtInf: withGroup), "Sports")
        XCTAssertNil(M3UPlaylist.attribute("group-title", fromExtInf: "#EXTINF:-1,No Attrs"))
        XCTAssertNil(M3UPlaylist.attribute("group-title", fromExtInf: #"#EXTINF:-1 group-title="",Empty"#))
    }

    func testMixedGroupedAndUngroupedEntries() {
        let text = """
        #EXTM3U
        #EXTINF:-1 group-title="Movies",Film One
        http://host.tv/film1.m3u8
        #EXTINF:-1,No Group
        http://host.tv/plain.m3u8
        #EXTINF:-1 group-title="Movies",Film Two
        http://host.tv/film2.m3u8
        """
        let entries = M3UPlaylist.parse(text)
        XCTAssertEqual(entries.map(\.groupTitle), ["Movies", nil, "Movies"])
    }

    func testHLSMediaPlaylistIsNotAChannelList() {
        let text = """
        #EXTM3U
        #EXT-X-VERSION:3
        #EXT-X-TARGETDURATION:10
        #EXTINF:9.9,
        http://host/seg1.ts
        """
        XCTAssertEqual(M3UPlaylist.parse(text), [])
    }

    func testPlainURLListUsesHostAsTitle() {
        let text = """
        http://a.tv/1.mp4
        https://b.tv/2.mp4
        """
        XCTAssertEqual(M3UPlaylist.parse(text), [
            .init(title: "a.tv", url: URL(string: "http://a.tv/1.mp4")!),
            .init(title: "b.tv", url: URL(string: "https://b.tv/2.mp4")!),
        ])
    }

    func testSkipsCommentsBlanksAndNonHTTPLines() {
        let text = """
        #EXTM3U
        # a stray comment

        ftp://nope/x.mp4
        relative/path.ts
        #EXTINF:-1,Good
        https://ok.tv/good.mp4
        """
        XCTAssertEqual(M3UPlaylist.parse(text),
                       [.init(title: "Good", url: URL(string: "https://ok.tv/good.mp4")!)])
    }

    func testEmptyOrJunkReturnsNothing() {
        XCTAssertEqual(M3UPlaylist.parse(""), [])
        XCTAssertEqual(M3UPlaylist.parse("not a playlist at all"), [])
    }

    func testExtInfWithoutTitleFallsBackToHost() {
        let text = """
        #EXTM3U
        #EXTINF:-1,
        https://fallback.tv/x.m3u8
        """
        XCTAssertEqual(M3UPlaylist.parse(text),
                       [.init(title: "fallback.tv", url: URL(string: "https://fallback.tv/x.m3u8")!)])
    }
}
