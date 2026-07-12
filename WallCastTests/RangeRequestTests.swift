//  RangeRequestTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class RangeRequestTests: XCTestCase {

    // MARK: - No header / full file

    func testNoRangeHeaderReturnsFullFile() {
        guard case .success(let r) = RangeRequest.parse("", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 0)
        XCTAssertEqual(r.end, 999)
        XCTAssertFalse(r.isPartial)
    }

    func testZeroSizeFileReturnsFullRangeNotPartial() {
        guard case .success(let r) = RangeRequest.parse("bytes=0-", fullSize: 0) else {
            XCTFail("expected success"); return
        }
        XCTAssertFalse(r.isPartial)
    }

    // MARK: - Open-ended range

    func testOpenEndedRangeFromStart() {
        guard case .success(let r) = RangeRequest.parse("bytes=0-", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 0)
        XCTAssertEqual(r.end, 999)
        XCTAssertTrue(r.isPartial)
    }

    func testOpenEndedRangeFromOffset() {
        guard case .success(let r) = RangeRequest.parse("bytes=500-", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 500)
        XCTAssertEqual(r.end, 999)
        XCTAssertTrue(r.isPartial)
    }

    // MARK: - Closed range

    func testClosedRangeClampedToFileSize() {
        guard case .success(let r) = RangeRequest.parse("bytes=100-200", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 100)
        XCTAssertEqual(r.end, 200)
        XCTAssertTrue(r.isPartial)
    }

    func testClosedRangeEndBeyondFileSizeClamps() {
        guard case .success(let r) = RangeRequest.parse("bytes=900-9999", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.end, 999)
    }

    // MARK: - Suffix range

    func testSuffixRange() {
        guard case .success(let r) = RangeRequest.parse("bytes=-500", fullSize: 1000) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 500)
        XCTAssertEqual(r.end, 999)
        XCTAssertTrue(r.isPartial)
    }

    func testSuffixRangeLargerThanFileGivesWholeFile() {
        guard case .success(let r) = RangeRequest.parse("bytes=-9999", fullSize: 100) else {
            XCTFail("expected success"); return
        }
        XCTAssertEqual(r.start, 0)
        XCTAssertEqual(r.end, 99)
    }

    // MARK: - 416 triggers

    func testStartBeyondEndOfFileIsFailure() {
        if case .success = RangeRequest.parse("bytes=1000-", fullSize: 1000) {
            XCTFail("expected failure for start >= fullSize")
        }
    }

    func testInvertedRangeIsFailure() {
        if case .success = RangeRequest.parse("bytes=200-100", fullSize: 1000) {
            XCTFail("expected failure for end < start")
        }
    }

    func testMalformedSpecIsFailure() {
        if case .success = RangeRequest.parse("bytes=abc-def", fullSize: 1000) {
            XCTFail("expected failure for non-numeric bounds")
        }
    }
}
