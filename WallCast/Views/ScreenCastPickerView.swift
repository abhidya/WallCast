//  ScreenCastPickerView.swift
//  WallCast — two-step picker: (1) pick a screen source (display or window),
//  (2) pick one or more renderer targets, then start the cast.
//  MIT License

import SwiftUI
import ScreenCaptureKit

struct ScreenCastPickerView: View {
    @EnvironmentObject private var controller: CastController
    @Environment(\.dismiss) private var dismiss

    @State private var content: SCShareableContent?
    @State private var loadError: String?
    @State private var isLoading = true
    @State private var selectedSource: ScreenCastSource?
    @State private var selectedTargets: Set<CastTarget> = []
    @State private var isCasting = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if isLoading {
                loadingBody
            } else if let err = loadError {
                errorBody(err)
            } else {
                pickerBody
            }
        }
        .frame(minWidth: 460, minHeight: 520)
        .task { await loadContent() }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Label("Share Screen", systemImage: "rectangle.on.rectangle")
                .font(.headline)
            Spacer()
            if controller.screenCastState == .capturing {
                Button("Stop Cast", role: .destructive) {
                    controller.stopScreenCast()
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding()
    }

    // MARK: - Loading / error

    private var loadingBody: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Checking screen recording permission…")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorBody(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.shield")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Open Screen Recording Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Main picker body

    private var pickerBody: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sourceSection
                    Divider().padding(.vertical, 8)
                    targetSection
                }
                .padding()
            }
            Divider()
            footer
        }
    }

    // MARK: - Source section

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Source")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            if let displays = content?.displays, !displays.isEmpty {
                Text("Displays")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                ForEach(displays, id: \.displayID) { display in
                    SourceRow(
                        icon: "display",
                        title: "Display \(display.displayID)",
                        subtitle: "\(Int(display.width)) × \(Int(display.height))",
                        isSelected: isSelectedDisplay(display)
                    ) {
                        selectedSource = .display(display)
                    }
                }
            }

            if let windows = content?.windows.filter({ $0.owningApplication != nil && !($0.title?.isEmpty ?? true) }),
               !windows.isEmpty {
                Text("Windows")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 8)
                ForEach(windows, id: \.windowID) { window in
                    SourceRow(
                        icon: "macwindow",
                        title: window.title.flatMap { $0.isEmpty ? nil : $0 } ?? (window.owningApplication?.applicationName ?? "Window"),
                        subtitle: window.owningApplication?.applicationName ?? "",
                        isSelected: isSelectedWindow(window)
                    ) {
                        selectedSource = .window(window)
                    }
                }
            }
        }
    }

    // MARK: - Target section

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cast To")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            #if MAS_BUILD
            let hasAnyTarget = !controller.renderers.isEmpty || !controller.chromecasts.isEmpty
            #else
            let hasAnyTarget = !controller.renderers.isEmpty || !controller.chromecasts.isEmpty || !controller.airPlayDevices.isEmpty
            #endif
            if !hasAnyTarget {
                Text("No renderers found. Make sure a TV or renderer is on the same network.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(controller.renderers) { renderer in
                TargetRow(
                    target: .dlna(renderer),
                    isChecked: selectedTargets.contains(.dlna(renderer))
                ) { selectedTargets.toggle(.dlna(renderer)) }
            }
            ForEach(controller.chromecasts) { device in
                TargetRow(
                    target: .chromecast(device),
                    isChecked: selectedTargets.contains(.chromecast(device))
                ) { selectedTargets.toggle(.chromecast(device)) }
            }
            #if !MAS_BUILD
            ForEach(controller.airPlayDevices) { device in
                TargetRow(
                    target: .airPlay(device),
                    isChecked: selectedTargets.contains(.airPlay(device))
                ) { selectedTargets.toggle(.airPlay(device)) }
            }
            #endif
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if let source = selectedSource {
                Label(sourceLabel(source), systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            } else {
                Text("Select a source above")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(isCasting ? "Starting…" : "Start Cast") {
                guard let source = selectedSource else { return }
                isCasting = true
                Task {
                    await controller.startScreenCast(source: source, to: Array(selectedTargets))
                    isCasting = false
                    dismiss()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedSource == nil || selectedTargets.isEmpty || isCasting)
        }
        .padding()
    }

    // MARK: - Helpers

    private func loadContent() async {
        do {
            let c = try await ScreenCastSession.availableContent()
            await MainActor.run {
                content = c
                // Pre-select all known renderers
                for r in controller.renderers { selectedTargets.insert(.dlna(r)) }
                for cc in controller.chromecasts { selectedTargets.insert(.chromecast(cc)) }
                #if !MAS_BUILD
                for ap in controller.airPlayDevices { selectedTargets.insert(.airPlay(ap)) }
                #endif
                isLoading = false
            }
        } catch {
            await MainActor.run {
                loadError = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func isSelectedDisplay(_ display: SCDisplay) -> Bool {
        if case .display(let d) = selectedSource { return d.displayID == display.displayID }
        return false
    }

    private func isSelectedWindow(_ window: SCWindow) -> Bool {
        if case .window(let w) = selectedSource { return w.windowID == window.windowID }
        return false
    }

    private func sourceLabel(_ source: ScreenCastSource) -> String {
        switch source {
        case .display(let d): return "Display \(d.displayID)"
        case .window(let w):  return w.title.flatMap { $0.isEmpty ? nil : $0 } ?? "Window"
        }
    }
}

// MARK: - Source row

private struct SourceRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "\(icon).fill" : icon)
                    .frame(width: 22)
                    .foregroundStyle(isSelected ? .purple : .primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(.purple).fontWeight(.semibold)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(isSelected ? Color.purple.opacity(0.08) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Target row

private struct TargetRow: View {
    let target: CastTarget
    let isChecked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isChecked ? .purple : .secondary)
                Image(systemName: targetIcon)
                    .frame(width: 20)
                    .foregroundStyle(targetColor)
                Text(target.displayName).lineLimit(1)
                Spacer()
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var targetIcon: String {
        switch target {
        case .dlna:       return "tv"
        case .chromecast: return "dot.radiowaves.left.and.right"
        #if !MAS_BUILD
        case .airPlay:    return "airplayvideo"
        #endif
        }
    }

    private var targetColor: Color {
        switch target {
        case .dlna:       return .primary
        case .chromecast: return .orange
        #if !MAS_BUILD
        case .airPlay:    return .blue
        #endif
        }
    }
}

// MARK: - Set toggle helper

private extension Set {
    mutating func toggle(_ element: Element) {
        if contains(element) { remove(element) } else { insert(element) }
    }
}
