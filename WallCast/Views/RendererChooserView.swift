//  RendererChooserView.swift
//  WallCast — reusable renderer picker with discovery recovery.
//  MIT License

import SwiftUI

struct RendererChooserView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selection: RendererSelection
    let isDiscovering: Bool
    let onSelect: (DLNADevice) -> Void
    let onRefresh: () -> Void
    let onAddManually: (String) -> Void

    @State private var manualAddress = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if selection.hasRenderers {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionHeader("TVs and projectors")
                            ForEach(selection.sortedRenderers) { renderer in
                                Button {
                                    onSelect(renderer)
                                    dismiss()
                                } label: {
                                    RendererChoiceRow(
                                        renderer: renderer,
                                        isPreferred: renderer.id == selection.preferredRendererID
                                    )
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 10)
                                    .contentShape(Rectangle())
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(
                                                renderer.id == selection.preferredRendererID ?
                                                    Color.accentColor.opacity(0.5) :
                                                    Color.secondary.opacity(0.2)
                                            )
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("rendererChooser.renderer.\(rendererChooserAccessibilityID(for: renderer.id))")
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionHeader("TVs and projectors")
                            EmptyRendererChoiceView(isDiscovering: isDiscovering)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("Find a device")
                        Button {
                            onRefresh()
                        } label: {
                            Label(isDiscovering ? "Searching..." : "Search Again", systemImage: "arrow.clockwise")
                        }
                        .disabled(isDiscovering)

                        HStack {
                            TextField(ManualAddCopy.placeholder, text: $manualAddress)
                                .textFieldStyle(.roundedBorder)
                            Button {
                                let address = manualAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                                manualAddress = ""
                                onAddManually(address)
                            } label: {
                                Label("Add", systemImage: "plus")
                            }
                            .disabled(manualAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(title)
            .accessibilityIdentifier("rendererChooser")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("rendererChooser.cancelButton")
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
    }
}

private struct RendererChoiceRow: View {
    let renderer: DLNADevice
    let isPreferred: Bool
    @EnvironmentObject private var controller: CastController

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isPreferred ? "checkmark.circle.fill" : "tv")
                .font(.title3)
                .foregroundColor(isPreferred ? .accentColor : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.displayName(for: renderer))
                    .font(.headline)
                    .foregroundStyle(.primary)

                HStack(spacing: 4) {
                    if !renderer.manufacturer.isEmpty { Text(renderer.manufacturer) }
                    if !renderer.modelName.isEmpty { Text("· \(renderer.modelName)") }
                    if renderer.manuallyAdded { Text(HomeDeviceCopy.addedManuallyBadge) }
                    if isPreferred { Text("· last used") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

private func rendererChooserAccessibilityID(for rendererID: String) -> String {
    rendererID.replacingOccurrences(of: ":", with: "-")
}

private struct EmptyRendererChoiceView: View {
    let isDiscovering: Bool

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: isDiscovering ? "dot.radiowaves.left.and.right" : "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(isDiscovering ? "Searching for TVs and projectors" : "No TVs or projectors found")
                .font(.headline)
            Text("Use Search Again or add the device IP address from the same Wi-Fi network.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .accessibilityIdentifier("rendererChooser.emptyState")
    }
}
