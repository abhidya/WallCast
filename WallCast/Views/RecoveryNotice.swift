//  RecoveryNotice.swift
//  WallCast
//  MIT License

import SwiftUI

struct RecoveryNotice: View {
    let suggestion: RecoverySuggestion
    var onAction: ((RecoverySuggestion.Action) -> Void)?
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.yellow)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 5) {
                Text(suggestion.title)
                    .font(.headline)
                Text(suggestion.message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let onAction {
                    HStack {
                        actionButtons(onAction)
                    }
                }
            }
            if let onDismiss {
                Spacer(minLength: 8)
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Dismiss")
                .accessibilityIdentifier("recoveryNotice.dismissButton")
            }
        }
        .padding(.vertical, 6)
        .accessibilityIdentifier("recoveryNotice")
    }

    private func actionButtons(_ onAction: @escaping (RecoverySuggestion.Action) -> Void) -> some View {
        Group {
            if let actionTitle = suggestion.actionTitle, let action = suggestion.action {
                Button(actionTitle) { onAction(action) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("recoveryNotice.primaryAction")
            }
            if let secondaryTitle = suggestion.secondaryActionTitle, let action = suggestion.secondaryAction {
                Button(secondaryTitle) { onAction(action) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("recoveryNotice.secondaryAction")
            }
        }
    }
}
