//  SettingsView.swift
//  WallCast — the standard macOS Settings window (⌘,), so account and
//  behavior options live in one place instead of inside casting flows.
//  MIT License

import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsPane()
                .tabItem { Label("General", systemImage: "gearshape") }
            SubtitleAccountPane()
                .tabItem { Label("Subtitles", systemImage: "captions.bubble") }
        }
        .frame(width: 460)
    }
}

private struct GeneralSettingsPane: View {
    @EnvironmentObject private var controller: CastController

    var body: some View {
        Form {
            Section {
                Toggle("Autocast", isOn: $controller.autocastEnabled)
                    .accessibilityIdentifier("settings.autocastToggle")
                Text("When the renderer you were casting to drops off the network and reappears in discovery, resume the cast automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Source code") {
                    Link("github.com/abhidya/WallMapper", destination: URL(string: "https://github.com/abhidya/WallCast")!)
                }
                Text("WallCast is free and open source. No ads, no subscriptions, no tracking — every feature is included.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 8)
    }
}

/// Same fields and save path as the Now Playing subtitle-settings sheet, in
/// Settings-window chrome: no Cancel/Save toolbar, an explicit Save button,
/// and no automatic re-run of the current subtitle search.
private struct SubtitleAccountPane: View {
    @EnvironmentObject private var controller: CastController

    @State private var apiKey = ""
    @State private var username = ""
    @State private var password = ""
    @State private var languages = "en"
    @State private var autoSearch = true
    @State private var includeHearingImpaired = true
    @State private var includeMachineTranslated = false
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                SecureField("API Key", text: $apiKey)
                TextField("Username", text: $username)
                SecureField("Password", text: $password)
                TextField("Languages", text: $languages)
                Link("Get API Key", destination: URL(string: "https://www.opensubtitles.com/consumers")!)
            } header: {
                Text("OpenSubtitles account")
            } footer: {
                Text("Optional. Uses your own free OpenSubtitles account; the password is stored in the macOS Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Search") {
                Toggle(SubtitleCopy.searchFromVideoName, isOn: $autoSearch)
                Toggle(SubtitleCopy.includeHearingImpaired, isOn: $includeHearingImpaired)
                Toggle(SubtitleCopy.includeMachineTranslated, isOn: $includeMachineTranslated)
            }
            Section {
                HStack {
                    if saved {
                        Label("Saved", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    Spacer()
                    Button("Save") { save() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("settings.subtitlesSaveButton")
                }
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 8)
        .onAppear(perform: load)
    }

    private func load() {
        let settings = controller.openSubtitlesSettings
        apiKey = settings.apiKey
        username = settings.username
        password = controller.openSubtitlesPassword
        languages = settings.languages
        autoSearch = settings.autoSearchFilenames
        includeHearingImpaired = settings.includeHearingImpaired
        includeMachineTranslated = settings.includeMachineTranslated
        saved = false
    }

    private func save() {
        controller.updateOpenSubtitlesSettings(
            OpenSubtitlesSettings(
                apiKey: apiKey,
                username: username,
                languages: languages,
                autoSearchFilenames: autoSearch,
                includeHearingImpaired: includeHearingImpaired,
                includeMachineTranslated: includeMachineTranslated
            ),
            password: password
        )
        saved = true
    }
}
