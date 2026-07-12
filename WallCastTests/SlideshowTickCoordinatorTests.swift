//  SlideshowTickCoordinatorTests.swift
//  WallCastTests
//  MIT License

import XCTest
@testable import WallCast

final class SlideshowTickCoordinatorTests: XCTestCase {
    func testAllConditionsTrueSchedulesTick() {
        XCTAssertTrue(SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: true, currentIsImage: true, isCasting: true
        ))
    }

    func testSlideshowDisabledBlocksTick() {
        XCTAssertFalse(SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: false, currentIsImage: true, isCasting: true
        ))
    }

    func testNonImageEntryBlocksTick() {
        XCTAssertFalse(SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: true, currentIsImage: false, isCasting: true
        ))
    }

    func testNotCastingBlocksTick() {
        XCTAssertFalse(SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: true, currentIsImage: true, isCasting: false
        ))
    }

    func testAllConditionsFalseBlocksTick() {
        XCTAssertFalse(SlideshowTickCoordinator.shouldTick(
            slideshowEnabled: false, currentIsImage: false, isCasting: false
        ))
    }
}
