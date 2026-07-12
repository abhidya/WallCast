//  DiagnosticsView.swift
//  WallCast — compact troubleshooting view for discovery/control failures.
//  MIT License

import SwiftUI

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

struct DiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    let report: DiagnosticsReport
    @State private var copied = false
    @State private var showTechnicalDetails = false

    var body: some View {
        NavigationStack {
            List {
                Section("Summary") {
                    Label(scanSummary, systemImage: report.recentFailures.isEmpty ? "checkmark.circle" : "exclamationmark.triangle")
                    deviceCountsRow
                    if let ended = report.scanEndedAt {
                        Text("Last scan: \(ended.formatted(date: .abbreviated, time: .standard))")
                            .foregroundStyle(.secondary)
                    }
                }

                if !report.recentFailures.isEmpty {
                    Section("Needs attention") {
                        ForEach(report.recentFailures.suffix(5)) { event in
                            DiagnosticEventRow(event: event)
                        }
                    }
                }

                Section("Recovery") {
                    Label("Keep the TV/projector awake and on the same Wi-Fi.", systemImage: "wifi")
                    Label("Use Add TV Manually if search misses a device.", systemImage: "plus.circle")
                    Label("Copy this report when filing a device-compatibility issue.", systemImage: "doc.on.doc")
                }

                if showTechnicalDetails {
                    Section("Technical details") {
                        technicalDetailsContent
                    }
                }
            }
            .navigationTitle("Diagnostics")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button(showTechnicalDetails ? "Hide Details" : "Details") {
                        showTechnicalDetails.toggle()
                    }
                    .accessibilityIdentifier("diagnostics.technicalDetailsButton")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(copied ? "Copied" : "Copy Report") {
                        copy(report.copyText())
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                    }
                    .accessibilityIdentifier("diagnostics.copyReportButton")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("diagnostics.doneButton")
                }
            }
        }
    }

    private var scanSummary: String {
        if report.deviceCounts.renderers > 0 {
            return "\(report.deviceCounts.renderers) TVs/projectors found"
        }
        if report.isScanKnown {
            return "No TV or projector found yet"
        }
        return "No scan has run yet"
    }

    private var deviceCountsRow: some View {
        HStack {
            Label("\(report.deviceCounts.renderers)", systemImage: "tv")
            Spacer()
            Label("\(report.deviceCounts.servers)", systemImage: "externaldrive.connected.to.line.below")
            Spacer()
            Label("\(report.deviceCounts.other)", systemImage: "questionmark.circle")
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var technicalDetailsContent: some View {
        if report.searchTargets.isEmpty {
            Text("No network search details recorded.")
                .foregroundStyle(.secondary)
        } else {
            ForEach(report.searchTargets, id: \.self) { target in
                Text(target).font(.caption.monospaced())
            }
        }

        if !report.discoveredLocations.isEmpty {
            Divider()
            ForEach(report.discoveredLocations, id: \.self) { location in
                Text(location.absoluteString)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }

        if !report.descriptionFetches.isEmpty {
            Divider()
            ForEach(report.descriptionFetches) { fetch in
                VStack(alignment: .leading, spacing: 2) {
                    Text(fetch.status.label)
                    Text(fetch.location.absoluteString)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }

        if !report.events.isEmpty {
            Divider()
            ForEach(report.events.suffix(12)) { event in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("[\(event.level.rawValue)]")
                            .font(.caption.monospaced().bold())
                            .foregroundStyle(event.level == .failure ? .red : event.level == .warning ? .orange : .secondary)
                        Text(event.timestamp, style: .time)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Text("\(event.title): \(event.detail)")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif os(iOS)
        UIPasteboard.general.string = text
        #endif
    }
}

private struct DiagnosticEventRow: View {
    let event: DiagnosticsReport.Event

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(event.title)
                .font(.headline)
            Text(event.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
    }
}
