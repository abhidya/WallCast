//  DiagnosticsReport.swift
//  WallCast — copyable, user-safe troubleshooting state.
//  MIT License

import Foundation

struct DiagnosticsReport: Equatable {
    struct DeviceCounts: Equatable {
        var renderers = 0
        var servers = 0
        var other = 0
        var chromecasts = 0
    }

    struct DescriptionFetch: Identifiable, Equatable {
        enum Status: Equatable {
            case loaded(name: String, kind: DLNADevice.Kind)
            case failed(message: String)

            var label: String {
                switch self {
                case .loaded(let name, let kind): return "Loaded \(kind.rawValue): \(name)"
                case .failed(let message): return "Failed: \(message)"
                }
            }
        }

        let location: URL
        var status: Status

        var id: String { location.absoluteString }
    }

    struct Event: Identifiable, Equatable {
        enum Level: String, Equatable {
            case info = "Info"
            case warning = "Warning"
            case failure = "Failure"
        }

        let id: UUID
        let timestamp: Date
        let level: Level
        let title: String
        let detail: String

        init(
            id: UUID = UUID(),
            timestamp: Date,
            level: Level,
            title: String,
            detail: String
        ) {
            self.id = id
            self.timestamp = timestamp
            self.level = level
            self.title = title
            self.detail = detail
        }
    }

    var scanStartedAt: Date?
    var scanEndedAt: Date?
    var searchTargets: [String] = []
    var discoveredLocations: [URL] = []
    var descriptionFetches: [DescriptionFetch] = []
    var deviceCounts = DeviceCounts()
    var events: [Event] = []

    var isScanKnown: Bool { scanStartedAt != nil || scanEndedAt != nil }
    var recentFailures: [Event] { events.filter { $0.level == .failure } }

    mutating func startScan(searchTargets: [String], now: Date = Date()) {
        scanStartedAt = now
        scanEndedAt = nil
        self.searchTargets = searchTargets
        discoveredLocations = []
        descriptionFetches = []
        record(.info, "Discovery started", "Searching for TVs, projectors, and media servers.", now: now)
    }

    mutating func finishScan(devices: [DLNADevice], now: Date = Date()) {
        scanEndedAt = now
        updateDeviceCounts(devices)
        record(
            .info,
            "Discovery finished",
            "\(deviceCounts.renderers) renderer(s), \(deviceCounts.servers) server(s), \(deviceCounts.other) other device(s), \(deviceCounts.chromecasts) Chromecast(s).",
            now: now
        )
    }

    mutating func updateDeviceCounts(_ devices: [DLNADevice]) {
        deviceCounts = DeviceCounts(
            renderers: devices.filter { $0.kind == .renderer }.count,
            servers: devices.filter { $0.kind == .server }.count,
            other: devices.filter { $0.kind == .other }.count,
            chromecasts: deviceCounts.chromecasts
        )
    }

    mutating func updateChromecastCount(_ count: Int) {
        deviceCounts.chromecasts = count
    }

    mutating func recordLocation(_ location: URL, now: Date = Date()) {
        if !discoveredLocations.contains(location) {
            discoveredLocations.append(location)
        }
        record(.info, "Device replied", location.absoluteString, now: now)
    }

    mutating func recordDescriptionLoaded(location: URL, device: DLNADevice, now: Date = Date()) {
        upsertDescriptionFetch(
            DescriptionFetch(location: location, status: .loaded(name: device.friendlyName, kind: device.kind))
        )
        record(.info, "Device description loaded", "\(device.friendlyName) (\(device.kind.rawValue))", now: now)
    }

    mutating func recordDescriptionFailed(location: URL, error: Error, now: Date = Date()) {
        let message = Self.safeMessage(error)
        upsertDescriptionFetch(DescriptionFetch(location: location, status: .failed(message: message)))
        record(.failure, "Device description failed", "\(location.absoluteString): \(message)", now: now)
    }

    mutating func recordManualAdd(address: String, succeeded: Bool, detail: String, now: Date = Date()) {
        record(succeeded ? .info : .failure, succeeded ? "Manual add succeeded" : "Manual add failed", "\(address): \(detail)", now: now)
    }

    mutating func recordFailure(title: String, detail: String, now: Date = Date()) {
        record(.failure, title, detail, now: now)
    }

    mutating func recordJamEnqueue(url: URL, now: Date = Date()) {
        record(.info, "Jam: queued", url.absoluteString, now: now)
    }

    mutating func recordControlFailure(action: String, device: DLNADevice, error: Error, now: Date = Date()) {
        record(.failure, "\(action) failed", "\(device.friendlyName): \(Self.safeMessage(error))", now: now)
    }

    mutating func recordServerBrowseFailure(server: DLNADevice, objectID: String, error: Error, now: Date = Date()) {
        record(.failure, "Server browse failed", "\(server.friendlyName) object \(objectID): \(Self.safeMessage(error))", now: now)
    }

    func copyText(now: Date = Date()) -> String {
        let formatter = Self.formatter
        var lines: [String] = [
            "WallCast Diagnostics",
            "Generated: \(formatter.string(from: now))",
            "",
            "Summary",
            "- Last scan started: \(scanStartedAt.map { formatter.string(from: $0) } ?? "Never")",
            "- Last scan ended: \(scanEndedAt.map { formatter.string(from: $0) } ?? "Not finished")",
            "- Devices: \(deviceCounts.renderers) renderer(s), \(deviceCounts.servers) server(s), \(deviceCounts.other) other, \(deviceCounts.chromecasts) Chromecast(s)",
            "",
            "Search targets",
        ]

        lines += searchTargets.isEmpty ? ["- None recorded"] : searchTargets.map { "- \($0)" }
        lines.append("")
        lines.append("Discovered LOCATION URLs")
        lines += discoveredLocations.isEmpty ? ["- None recorded"] : discoveredLocations.map { "- \($0.absoluteString)" }
        lines.append("")
        lines.append("Description fetches")
        lines += descriptionFetches.isEmpty ? ["- None recorded"] : descriptionFetches.map { "- \($0.location.absoluteString): \($0.status.label)" }
        lines.append("")
        lines.append("Recent events")
        lines += events.suffix(12).map {
            "- \(formatter.string(from: $0.timestamp)) [\($0.level.rawValue)] \($0.title): \($0.detail)"
        }
        return lines.joined(separator: "\n")
    }

    private mutating func record(_ level: Event.Level, _ title: String, _ detail: String, now: Date) {
        events.append(Event(timestamp: now, level: level, title: title, detail: detail))
        if events.count > 40 {
            events.removeFirst(events.count - 40)
        }
    }

    private mutating func upsertDescriptionFetch(_ fetch: DescriptionFetch) {
        if let index = descriptionFetches.firstIndex(where: { $0.location == fetch.location }) {
            descriptionFetches[index] = fetch
        } else {
            descriptionFetches.append(fetch)
        }
    }

    private static func safeMessage(_ error: Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        return error.localizedDescription
    }

    private static var formatter: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
