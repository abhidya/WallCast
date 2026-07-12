//  SlideshowTickCoordinator.swift
//  WallCast
//  MIT License
//
//  Pure predicate: given the current slideshow + playback state, should a tick be scheduled?
//  CastController owns the Task and the sleep; this module owns the decision.

import Foundation

enum SlideshowTickCoordinator {
    /// Returns true when all three conditions for scheduling a slideshow tick are met:
    /// the slideshow is enabled, the current entry is an image, and a cast is active.
    static func shouldTick(
        slideshowEnabled: Bool,
        currentIsImage: Bool,
        isCasting: Bool
    ) -> Bool {
        slideshowEnabled && currentIsImage && isCasting
    }
}
