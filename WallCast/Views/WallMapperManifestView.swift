//  WallMapperManifestView.swift
//  WallCast
//  MIT License

import SwiftUI

struct WallMapperProjectReviewState: Equatable {
    let wallCount: Int
    let maskCount: Int
    let availableMaskCount: Int
    let unavailableMaskCount: Int

    init(
        wallCount: Int,
        maskCount: Int,
        availableMaskCount: Int,
        unavailableMaskCount: Int
    ) {
        self.wallCount = wallCount
        self.maskCount = maskCount
        self.availableMaskCount = availableMaskCount
        self.unavailableMaskCount = unavailableMaskCount
    }

    init(manifest: WallMapperManifest) {
        self.init(
            wallCount: manifest.wallCount,
            maskCount: manifest.maskCount,
            availableMaskCount: manifest.availableMaskCount,
            unavailableMaskCount: manifest.unavailableMaskCount
        )
    }

    var showsChooseFolder: Bool {
        unavailableMaskCount > 0
    }

    var summary: String {
        let walls = "\(wallCount) wall" + (wallCount == 1 ? "" : "s")
        let ready = "\(availableMaskCount) file" + (availableMaskCount == 1 ? "" : "s") + " ready"
        guard unavailableMaskCount > 0 else {
            return "\(walls), \(ready)"
        }
        let missing = "\(unavailableMaskCount) missing"
        return "\(walls), \(ready), \(missing)"
    }
}

struct WallMapperWallReviewState: Equatable {
    let maskCount: Int
    let availableMaskCount: Int
    let unavailableMaskCount: Int

    init(maskCount: Int, availableMaskCount: Int, unavailableMaskCount: Int) {
        self.maskCount = maskCount
        self.availableMaskCount = availableMaskCount
        self.unavailableMaskCount = unavailableMaskCount
    }

    init(wall: WallMapperManifest.Wall) {
        self.init(
            maskCount: wall.maskCount,
            availableMaskCount: wall.availableMaskCount,
            unavailableMaskCount: wall.unavailableMaskCount
        )
    }

    var footer: String {
        guard maskCount > 0 else { return "No files" }
        guard unavailableMaskCount > 0 else {
            return "\(availableMaskCount) ready"
        }
        return "\(availableMaskCount) ready, \(unavailableMaskCount) missing"
    }
}

struct WallMapperCategoryReviewState: Equatable {
    let maskCount: Int
    let availableMaskCount: Int
    let unavailableMaskCount: Int

    init(maskCount: Int, availableMaskCount: Int, unavailableMaskCount: Int) {
        self.maskCount = maskCount
        self.availableMaskCount = availableMaskCount
        self.unavailableMaskCount = unavailableMaskCount
    }

    init(category: WallMapperManifest.Category) {
        self.init(
            maskCount: category.maskCount,
            availableMaskCount: category.availableMaskCount,
            unavailableMaskCount: category.unavailableMaskCount
        )
    }

    var canCast: Bool {
        availableMaskCount > 0
    }

    var subtitle: String {
        guard maskCount > 0 else { return "No files" }
        guard unavailableMaskCount > 0 else {
            return "\(availableMaskCount) ready"
        }
        return "\(availableMaskCount) ready, \(unavailableMaskCount) missing"
    }
}

struct WallMapperManifestView: View {
    @Environment(\.dismiss) private var dismiss

    let manifest: WallMapperManifest
    let onCastCategory: (WallMapperManifest.Category) -> Void
    let onChooseFolder: () -> Void
    let onChooseDifferentFile: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "map")
                            .font(.title3)
                            .foregroundStyle(.tint)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(manifest.displayName)
                                .font(.headline)
                                .lineLimit(1)
                            Text(projectState.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if projectState.showsChooseFolder {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Some files need access", systemImage: "exclamationmark.triangle")
                                .font(.headline)
                            Text("Choose the folder that contains this WallMapper project.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Button {
                                onChooseFolder()
                            } label: {
                                Label("Choose Folder", systemImage: "folder")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("wallMapper.chooseFolderButton")
                        }
                        .padding(.vertical, 4)
                    }
                }

                ForEach(manifest.walls) { wall in
                    Section {
                        ForEach(wall.categories) { category in
                            WallMapperCategoryRow(
                                category: category,
                                onCast: {
                                    onCastCategory(category)
                                    dismiss()
                                }
                            )
                        }
                    } header: {
                        Text(wall.name)
                    } footer: {
                        Text(WallMapperWallReviewState(wall: wall).footer)
                    }
                }
            }
            .navigationTitle("WallMapper Project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        onChooseDifferentFile()
                    } label: {
                        Label("Change Project", systemImage: "doc.badge.plus")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var projectState: WallMapperProjectReviewState {
        WallMapperProjectReviewState(manifest: manifest)
    }
}

private struct WallMapperCategoryRow: View {
    let category: WallMapperManifest.Category
    let onCast: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(iconColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(category.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(state.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if state.canCast {
                Button(action: onCast) {
                    Image(systemName: "play.rectangle")
                }
                .buttonStyle(.plain)
                .help("Cast this group")
                .accessibilityLabel("Cast \(category.name)")
                .accessibilityIdentifier("wallMapper.castCategoryButton.\(category.id)")
            }
        }
        .padding(.vertical, 2)
    }

    private var iconName: String {
        if category.maskCount == 0 { return "square.dashed" }
        if state.canCast { return "square.grid.2x2" }
        return "exclamationmark.triangle"
    }

    private var iconColor: Color {
        state.canCast ? .accentColor : .secondary
    }

    private var state: WallMapperCategoryReviewState {
        WallMapperCategoryReviewState(category: category)
    }
}
