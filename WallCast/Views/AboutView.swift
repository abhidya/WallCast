//  AboutView.swift
//  WallCast
//  MIT License

import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "tv.and.mediabox")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("WallCast")
                .font(.largeTitle.bold())
            Text("Free, open-source casting for TVs and projectors")
                .font(.headline)
                .foregroundStyle(.secondary)
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
               let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                Text("Version \(version) (\(build))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .accessibilityIdentifier("about.version")
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("No ads, ever", systemImage: "checkmark.circle")
                Label("No subscriptions or in-app purchases", systemImage: "checkmark.circle")
                Label("No tracking - zero data collected", systemImage: "checkmark.circle")
                Label("Pause, seek, and volume are free", systemImage: "checkmark.circle")
                Label("Add a TV manually when search fails", systemImage: "checkmark.circle")
                Label("MIT licensed and open source", systemImage: "checkmark.circle")
            }
            .font(.callout)
            .padding(.vertical)
            .accessibilityIdentifier("about.trustList")

            Text("Part of the WallMapper project.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("about.doneButton")
        }
        .padding(32)
        .frame(minWidth: 360)
        .accessibilityIdentifier("about.sheet")
    }
}
