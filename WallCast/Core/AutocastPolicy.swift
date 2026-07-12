//  AutocastPolicy.swift
//  WallCast
//  MIT License
//
//  Autocast: when the renderer we were casting to drops off and later comes back
//  (its description reappears in discovery), resume where we left off without the
//  user re-tapping. The decision is pure; the controller performs the resume.

import Foundation

enum AutocastPolicy {
    /// Resume automatically when the renderer that interrupted us is the one that
    /// just reappeared, and autocast is enabled.
    static func shouldAutoResume(
        recovery: PlaybackRecovery?,
        rediscovered device: DLNADevice,
        enabled: Bool
    ) -> Bool {
        guard enabled, let recovery else { return false }
        return device.id == recovery.rendererID
    }
}
