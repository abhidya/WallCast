//  PlaybackRecovery.swift
//  WallCast
//  MIT License

import Foundation

/// Snapshot of a cast that was interrupted — renderer, display name, and the
/// position at which it stopped. Non-nil means a resume is pending.
struct PlaybackRecovery: Equatable {
    let rendererID: String
    let rendererName: String
    let resumePosition: TimeInterval
}
