//  RecoveryActionRouter.swift
//  WallCast
//  MIT License
//
//  A recovery CTA maps to a different effect depending on where it is shown — a
//  "Try Again" in a server browser reloads the folder, the same action in the
//  subtitle section re-runs the search. The *effects* are therefore per-view
//  closures, but the *dispatch* (which effect each action invokes, with a
//  fallback for the rest) is identical structure that used to be a switch copied
//  into every view. This centralizes that dispatch into one testable value, so
//  adding a RecoverySuggestion.Action case is a one-place change.

import Foundation

struct RecoveryActionRouter {
    private let handlers: [RecoverySuggestion.Action: () -> Void]
    private let fallback: () -> Void

    /// - Parameters:
    ///   - fallback: invoked for any action without an explicit handler.
    ///   - handlers: the effect to run for each handled action.
    init(
        fallback: @escaping () -> Void,
        handlers: [RecoverySuggestion.Action: () -> Void]
    ) {
        self.fallback = fallback
        self.handlers = handlers
    }

    func callAsFunction(_ action: RecoverySuggestion.Action) {
        (handlers[action] ?? fallback)()
    }
}
