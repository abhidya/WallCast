//  WallCastLaunchArguments.swift
//  WallCast
//  MIT License

import Foundation

enum WallCastLaunchArguments {
    static let emptyDiscovery = "--wallcast-ui-empty"
    static let showManualAdd = "--wallcast-ui-show-manual-add"
    static let showAbout = "--wallcast-ui-show-about"
    static let diagnosticsFixture = "--wallcast-ui-diagnostics-fixture"
    static let showDiagnostics = "--wallcast-ui-show-diagnostics"
    static let subtitlesFixture = "--wallcast-ui-subtitles-fixture"
    static let discoveryErrorFixture = "--wallcast-ui-discovery-error-fixture"
    static let controlErrorFixture = "--wallcast-ui-control-error-fixture"
    static let quickCastNoRendererFixture = "--wallcast-ui-quick-cast-no-renderer-fixture"
    static let quickCastSingleRendererFixture = "--wallcast-ui-quick-cast-single-renderer-fixture"
    static let quickCastTwoRendererFixture = "--wallcast-ui-quick-cast-two-renderer-fixture"

    static func contains(_ argument: String, in arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(argument)
    }
}
