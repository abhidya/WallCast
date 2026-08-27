//  UnitTests.swift
//  WallCastTests — pure-logic unit tests (no network).
//  MIT License

import XCTest
@testable import WallCast

final class UPnPTimeTests: XCTestCase {
    func testParseStandardTime() {
        XCTAssertEqual(UPnPTime.parse("0:00:00"), 0)
        XCTAssertEqual(UPnPTime.parse("0:01:30"), 90)
        XCTAssertEqual(UPnPTime.parse("1:02:03"), 3723)
        XCTAssertEqual(UPnPTime.parse("12:00:00"), 43200)
    }

    func testParseFractionalSeconds() {
        // Some renderers report "0:00:01.500"
        XCTAssertEqual(UPnPTime.parse("0:00:01.500"), 1.5, accuracy: 0.001)
    }

    func testParseGarbageReturnsZero() {
        XCTAssertEqual(UPnPTime.parse(""), 0)
        XCTAssertEqual(UPnPTime.parse("NOT_IMPLEMENTED"), 0)
        XCTAssertEqual(UPnPTime.parse("1:2"), 0)
    }

    // MARK: parseInput

    func testParseInputSeconds() {
        XCTAssertEqual(UPnPTime.parseInput("45"), 45)
        XCTAssertEqual(UPnPTime.parseInput("0"), 0)
    }

    func testParseInputMinutesSeconds() {
        XCTAssertEqual(UPnPTime.parseInput("1:30"), 90)
        XCTAssertEqual(UPnPTime.parseInput("0:05"), 5)
        XCTAssertEqual(UPnPTime.parseInput("10:00"), 600)
    }

    func testParseInputHoursMinutesSeconds() {
        XCTAssertEqual(UPnPTime.parseInput("1:02:03"), 3723)
        XCTAssertEqual(UPnPTime.parseInput("0:00:00"), 0)
    }

    func testParseInputWithWhitespace() {
        XCTAssertEqual(UPnPTime.parseInput("  2:30  "), 150)
    }

    func testParseInputInvalid() {
        XCTAssertNil(UPnPTime.parseInput("abc"))
        XCTAssertNil(UPnPTime.parseInput("1:2:3:4"))
        XCTAssertNil(UPnPTime.parseInput(""))
    }

    func testFormatRoundTrip() {
        XCTAssertEqual(UPnPTime.format(0), "0:00:00")
        XCTAssertEqual(UPnPTime.format(90), "0:01:30")
        XCTAssertEqual(UPnPTime.format(3723), "1:02:03")
        for t: TimeInterval in [0, 1, 59, 60, 3599, 3600, 86399] {
            XCTAssertEqual(UPnPTime.parse(UPnPTime.format(t)), t, accuracy: 0.5)
        }
    }
}

final class SSDPParseTests: XCTestCase {
    func testParseLocationFromResponse() {
        let response = [
            "HTTP/1.1 200 OK",
            "CACHE-CONTROL: max-age=1800",
            "EXT:",
            "LOCATION: http://192.168.1.42:49152/description.xml",
            "SERVER: Linux UPnP/1.0 Sonos/57.3",
            "ST: urn:schemas-upnp-org:device:MediaRenderer:1",
            "USN: uuid:RINCON_abc::urn:schemas-upnp-org:device:MediaRenderer:1",
            "", "",
        ].joined(separator: "\r\n")
        XCTAssertEqual(
            SSDPDiscoverer.parseLocation(from: response)?.absoluteString,
            "http://192.168.1.42:49152/description.xml"
        )
    }

    func testParseLocationCaseInsensitiveHeader() {
        let response = "HTTP/1.1 200 OK\r\nLocation: http://10.0.0.5/desc.xml\r\n\r\n"
        XCTAssertEqual(SSDPDiscoverer.parseLocation(from: response)?.absoluteString, "http://10.0.0.5/desc.xml")
    }

    func testNoLocationReturnsNil() {
        XCTAssertNil(SSDPDiscoverer.parseLocation(from: "HTTP/1.1 200 OK\r\nEXT:\r\n\r\n"))
    }
}

final class MimeAndClassTests: XCTestCase {
    func testMimeTypes() {
        XCTAssertEqual(LocalFileServer.mimeType(for: "mp4"), "video/mp4")
        XCTAssertEqual(LocalFileServer.mimeType(for: "MKV"), "video/x-matroska")
        XCTAssertEqual(LocalFileServer.mimeType(for: "jpg"), "image/jpeg")
        XCTAssertEqual(LocalFileServer.mimeType(for: "srt"), "text/srt")
        XCTAssertEqual(LocalFileServer.mimeType(for: "vtt"), "text/vtt")
        XCTAssertEqual(LocalFileServer.mimeType(for: "unknown_ext"), "application/octet-stream")
    }

    func testUPnPClassFromMime() {
        XCTAssertEqual(CastController.upnpClass(forMime: "video/mp4"), "object.item.videoItem")
        XCTAssertEqual(CastController.upnpClass(forMime: "audio/mpeg"), "object.item.audioItem.musicTrack")
        XCTAssertEqual(CastController.upnpClass(forMime: "image/png"), "object.item.imageItem.photo")
    }

    func testXMLEscape() {
        XCTAssertEqual(SOAPClient.xmlEscape(#"a<b>&"c'"#), "a&lt;b&gt;&amp;&quot;c&apos;")
    }
}

final class MediaResourceDescriptorTests: XCTestCase {
    func testLocalFileDescriptorConsolidatesRendererMetadata() {
        let file = URL(fileURLWithPath: "/tmp/Movie.mp4")
        let served = URL(string: "http://192.168.1.5:9000/token/file.mp4")!
        let descriptor = MediaResourceDescriptor(localFile: file, servedURL: served)

        XCTAssertEqual(descriptor.uri, served.absoluteString)
        XCTAssertEqual(descriptor.title, "Movie.mp4")
        XCTAssertEqual(descriptor.mimeType, "video/mp4")
        XCTAssertEqual(descriptor.upnpClass, "object.item.videoItem")
        XCTAssertEqual(descriptor.protocolInfo, "http-get:*:video/mp4:DLNA.ORG_OP=01;DLNA.ORG_CI=0")
    }

    func testSubtitleDescriptorUsesRendererFriendlyTextMetadata() {
        let file = URL(fileURLWithPath: "/tmp/Movie.en.srt")
        let served = URL(string: "http://192.168.1.5:9000/token/file.srt")!
        let subtitle = MediaResourceDescriptor.Subtitle(localFile: file, servedURL: served)

        XCTAssertEqual(subtitle.uri, served.absoluteString)
        XCTAssertEqual(subtitle.fileName, "Movie.en.srt")
        XCTAssertEqual(subtitle.format, "srt")
        XCTAssertEqual(subtitle.mimeType, "text/srt")
        XCTAssertEqual(subtitle.protocolInfo, "http-get:*:text/srt:*")
    }

    func testServerItemDescriptorUsesDIDLMetadata() throws {
        let item = MediaItem(
            id: "1",
            parentID: "0",
            title: "Track",
            isContainer: false,
            resourceURL: URL(string: "http://nas.local/track.flac"),
            protocolInfo: "http-get:*:audio/flac:*",
            upnpClass: "object.item.audioItem.musicTrack"
        )

        let descriptor = try MediaResourceDescriptor(serverItem: item)
        XCTAssertEqual(descriptor.mimeType, "audio/flac")
        XCTAssertEqual(descriptor.upnpClass, "object.item.audioItem.musicTrack")
        XCTAssertEqual(descriptor.protocolInfo, "http-get:*:audio/flac:*")
    }

    func testServerItemDescriptorRequiresResourceURL() {
        let item = MediaItem(
            id: "1",
            parentID: "0",
            title: "Broken",
            isContainer: false,
            resourceURL: nil,
            protocolInfo: nil,
            upnpClass: ""
        )

        XCTAssertThrowsError(try MediaResourceDescriptor(serverItem: item))
    }
}

final class DeviceProbeTests: XCTestCase {
    func testCandidateURLsForHostProbeCommonPortsAndPaths() {
        let urls = DeviceProbe.candidateURLs(for: "192.168.1.50")
        XCTAssertEqual(urls.first?.absoluteString, "http://192.168.1.50:80/description.xml")
        XCTAssertTrue(urls.contains(URL(string: "http://192.168.1.50:49152/rootDesc.xml")!))
        XCTAssertEqual(urls.count, 40)
    }

    func testCandidateURLsPreserveExactDescriptionURL() {
        let url = DeviceProbe.candidateURLs(for: "http://tv.local:9197/upnp/desc.xml")
        XCTAssertEqual(url.map(\.absoluteString), ["http://tv.local:9197/upnp/desc.xml"])
    }
}

final class DeviceKindTests: XCTestCase {
    private func device(type: String, services: [String] = []) -> DLNADevice {
        DLNADevice(
            id: "uuid:test",
            friendlyName: "Test",
            manufacturer: "",
            modelName: "",
            deviceType: type,
            location: URL(string: "http://10.0.0.1/d.xml")!,
            services: services.map {
                UPnPService(serviceType: $0, controlURL: URL(string: "http://10.0.0.1/ctl")!)
            }
        )
    }

    func testRendererByDeviceType() {
        XCTAssertEqual(device(type: "urn:schemas-upnp-org:device:MediaRenderer:1").kind, .renderer)
    }

    func testServerByDeviceType() {
        XCTAssertEqual(device(type: "urn:schemas-upnp-org:device:MediaServer:1").kind, .server)
    }

    func testRendererByServiceFallback() {
        let d = device(type: "urn:custom:device:Thing:1",
                       services: ["urn:schemas-upnp-org:service:AVTransport:1"])
        XCTAssertEqual(d.kind, .renderer)
    }

    func testOther() {
        XCTAssertEqual(device(type: "urn:schemas-upnp-org:device:InternetGatewayDevice:1").kind, .other)
    }
}

final class RendererSelectionTests: XCTestCase {
    private func renderer(id: String, name: String) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: name,
            manufacturer: "Maker",
            modelName: "Model",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.1/\(id).xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://10.0.0.1/\(id)/ctl")!
                )
            ]
        )
    }

    func testSingleRendererCanQuickCastAutomatically() {
        let tv = renderer(id: "uuid:tv", name: "Living Room TV")
        let selection = RendererSelection(renderers: [tv], preferredRendererID: nil)

        XCTAssertTrue(selection.hasRenderers)
        XCTAssertEqual(selection.automaticQuickCastRenderer, tv)
    }

    func testMultipleRenderersRequireChooser() {
        let selection = RendererSelection(
            renderers: [
                renderer(id: "uuid:a", name: "TV"),
                renderer(id: "uuid:b", name: "Projector"),
            ],
            preferredRendererID: nil
        )

        XCTAssertNil(selection.automaticQuickCastRenderer)
    }

    func testPreferredRendererMovesFirstWithoutDroppingOthers() {
        let tv = renderer(id: "uuid:tv", name: "TV")
        let projector = renderer(id: "uuid:projector", name: "Projector")
        let speaker = renderer(id: "uuid:speaker", name: "Speaker")

        let selection = RendererSelection(
            renderers: [tv, projector, speaker],
            preferredRendererID: projector.id
        )

        XCTAssertEqual(selection.preferredRenderer, projector)
        XCTAssertEqual(selection.sortedRenderers.map(\.id), [projector.id, tv.id, speaker.id])
    }

    func testMissingPreferredRendererKeepsDiscoveryOrder() {
        let tv = renderer(id: "uuid:tv", name: "TV")
        let projector = renderer(id: "uuid:projector", name: "Projector")

        let selection = RendererSelection(
            renderers: [tv, projector],
            preferredRendererID: "uuid:gone"
        )

        XCTAssertNil(selection.preferredRenderer)
        XCTAssertEqual(selection.sortedRenderers.map(\.id), [tv.id, projector.id])
    }

    func testEmptySelectionExposesNoAutomaticDestination() {
        let selection = RendererSelection(renderers: [], preferredRendererID: nil)

        XCTAssertFalse(selection.hasRenderers)
        XCTAssertNil(selection.automaticQuickCastRenderer)
        XCTAssertTrue(selection.sortedRenderers.isEmpty)
    }
}

final class CastSourceRoutingTests: XCTestCase {
    private func renderer(id: String, name: String) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: name,
            manufacturer: "Maker",
            modelName: "Model",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.1/\(id).xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://10.0.0.1/\(id)/ctl")!
                )
            ]
        )
    }

    func testEmptySourceDoesNotRoute() {
        let tv = renderer(id: "uuid:tv", name: "Living Room TV")
        let routing = CastSourceRouting(
            rendererSelection: RendererSelection(renderers: [tv], preferredRendererID: nil)
        )

        XCTAssertNil(routing.decision(for: []))
    }

    func testSingleRendererRoutesDirectly() {
        let tv = renderer(id: "uuid:tv", name: "Living Room TV")
        let routing = CastSourceRouting(
            rendererSelection: RendererSelection(renderers: [tv], preferredRendererID: nil)
        )
        let files = [URL(fileURLWithPath: "/tmp/movie.mp4")]

        XCTAssertEqual(routing.decision(for: files), .castNow(tv))
    }

    func testMultipleRenderersRouteToChooser() {
        let routing = CastSourceRouting(
            rendererSelection: RendererSelection(
                renderers: [
                    renderer(id: "uuid:tv", name: "Living Room TV"),
                    renderer(id: "uuid:projector", name: "Office Projector"),
                ],
                preferredRendererID: nil
            )
        )
        let files = [URL(fileURLWithPath: "/tmp/movie.mp4")]

        XCTAssertEqual(routing.decision(for: files), .chooseRenderer)
    }

    func testNoRendererStillRoutesToChooserRecovery() {
        let routing = CastSourceRouting(
            rendererSelection: RendererSelection(renderers: [], preferredRendererID: nil)
        )
        let files = [URL(fileURLWithPath: "/tmp/movie.mp4")]

        XCTAssertEqual(routing.decision(for: files), .chooseRenderer)
    }
}

final class ReviewDemoModeTests: XCTestCase {
    func testRecognizesOnlyWallCastDemoLinks() {
        XCTAssertTrue(ReviewDemoMode.isRequest(URL(string: "wallcast://demo")!))
        XCTAssertTrue(ReviewDemoMode.isRequest(URL(string: "WALLCAST://DEMO")!))
        XCTAssertFalse(ReviewDemoMode.isRequest(URL(string: "wallcast://cast?url=https://example.com/video.mp4")!))
        XCTAssertFalse(ReviewDemoMode.isRequest(URL(string: "https://example.com/demo")!))
    }

    func testSampleMediaUsesAppleHTTPSStream() {
        XCTAssertEqual(ReviewDemoMode.sampleMediaURL.scheme, "https")
        XCTAssertEqual(ReviewDemoMode.sampleMediaURL.host, "devstreaming-cdn.apple.com")
        XCTAssertEqual(ReviewDemoMode.sampleMediaURL.pathExtension, "m3u8")
    }
}

final class DiagnosticsReportTests: XCTestCase {
    private enum FixtureError: LocalizedError {
        case failed

        var errorDescription: String? { "fixture failure" }
    }

    private func device(id: String, kind: DLNADevice.Kind) -> DLNADevice {
        let type: String
        let service: String
        switch kind {
        case .renderer:
            type = "urn:schemas-upnp-org:device:MediaRenderer:1"
            service = "urn:schemas-upnp-org:service:AVTransport:1"
        case .server:
            type = "urn:schemas-upnp-org:device:MediaServer:1"
            service = "urn:schemas-upnp-org:service:ContentDirectory:1"
        case .other:
            type = "urn:schemas-upnp-org:device:InternetGatewayDevice:1"
            service = "urn:schemas-upnp-org:service:WANIPConnection:1"
        }
        return DLNADevice(
            id: id,
            friendlyName: id,
            manufacturer: "",
            modelName: "",
            deviceType: type,
            location: URL(string: "http://10.0.0.2/\(id).xml")!,
            services: [
                UPnPService(serviceType: service, controlURL: URL(string: "http://10.0.0.2/\(id)/ctl")!)
            ]
        )
    }

    func testDiscoveryReportRecordsScanCountsAndSearchTargets() {
        var report = DiagnosticsReport()
        let started = Date(timeIntervalSince1970: 1_000)
        let ended = Date(timeIntervalSince1970: 1_006)

        report.startScan(searchTargets: ["renderer", "server"], now: started)
        report.finishScan(
            devices: [
                device(id: "tv", kind: .renderer),
                device(id: "nas", kind: .server),
                device(id: "router", kind: .other),
            ],
            now: ended
        )

        XCTAssertEqual(report.scanStartedAt, started)
        XCTAssertEqual(report.scanEndedAt, ended)
        XCTAssertEqual(report.searchTargets, ["renderer", "server"])
        XCTAssertEqual(report.deviceCounts.renderers, 1)
        XCTAssertEqual(report.deviceCounts.servers, 1)
        XCTAssertEqual(report.deviceCounts.other, 1)
    }

    func testDescriptionFetchesRecordSuccessAndFailure() {
        var report = DiagnosticsReport()
        let loaded = URL(string: "http://10.0.0.2/tv.xml")!
        let failed = URL(string: "http://10.0.0.3/bad.xml")!

        report.recordLocation(loaded)
        report.recordLocation(loaded)
        report.recordDescriptionLoaded(location: loaded, device: device(id: "Living Room TV", kind: .renderer))
        report.recordDescriptionFailed(location: failed, error: FixtureError.failed)

        XCTAssertEqual(report.discoveredLocations, [loaded])
        XCTAssertEqual(report.descriptionFetches.count, 2)
        XCTAssertEqual(report.recentFailures.last?.title, "Device description failed")
        XCTAssertTrue(report.copyText(now: Date(timeIntervalSince1970: 2_000)).contains("fixture failure"))
    }

    func testCopyReportDoesNotIncludeLocalFilePathsWhenControlFails() {
        var report = DiagnosticsReport()
        let renderer = device(id: "tv", kind: .renderer)

        report.recordControlFailure(
            action: "Local file cast",
            device: renderer,
            error: WallCastError.soapFault("Unsupported format")
        )
        let copy = report.copyText(now: Date(timeIntervalSince1970: 3_000))

        XCTAssertTrue(copy.contains("Local file cast failed"))
        XCTAssertTrue(copy.contains("Unsupported format"))
        XCTAssertFalse(copy.contains("/Users/"))
        XCTAssertFalse(copy.contains("/tmp/"))
    }
}

final class WallCastPersistenceTests: XCTestCase {
    private final class MemoryStore: WallCastDataStore {
        var values: [String: Data] = [:]

        func data(forKey key: String) -> Data? {
            values[key]
        }

        func setData(_ data: Data, forKey key: String) {
            values[key] = data
        }

        func removeData(forKey key: String) {
            values.removeValue(forKey: key)
        }
    }

    private func device(id: String, manuallyAdded: Bool) -> DLNADevice {
        DLNADevice(
            id: id,
            friendlyName: id,
            manufacturer: "Maker",
            modelName: "Model",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: URL(string: "http://10.0.0.4/\(id).xml")!,
            services: [
                UPnPService(
                    serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                    controlURL: URL(string: "http://10.0.0.4/\(id)/ctl")!
                )
            ],
            manuallyAdded: manuallyAdded
        )
    }

    func testPersistenceRoundTripsManualDevicesAndPreferredRenderer() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let manual = device(id: "manual-tv", manuallyAdded: true)
        let discovered = device(id: "discovered-tv", manuallyAdded: false)

        persistence.save(
            WallCastSavedState(
                manualDevices: [manual, discovered],
                preferredRendererID: discovered.id
            )
        )
        let loaded = persistence.load()

        XCTAssertEqual(loaded.manualDevices, [manual])
        XCTAssertEqual(loaded.preferredRendererID, discovered.id)
    }

    func testPersistenceRoundTripsSavedPlaylists() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let playlist = SavedPlaylist(
            name: "Sports",
            channels: [
                M3UPlaylist.Entry(title: "ESPN", url: URL(string: "http://test.tv/espn.m3u8")!, groupTitle: "Sports"),
                M3UPlaylist.Entry(title: "CNN", url: URL(string: "http://test.tv/cnn.m3u8")!),
            ]
        )

        var state = WallCastSavedState()
        state.savedPlaylists = [playlist]
        persistence.save(state)
        let loaded = persistence.load()

        XCTAssertEqual(loaded.savedPlaylists.count, 1)
        XCTAssertEqual(loaded.savedPlaylists[0].name, "Sports")
        XCTAssertEqual(loaded.savedPlaylists[0].channels.count, 2)
        XCTAssertEqual(loaded.savedPlaylists[0].channels[0].groupTitle, "Sports")
        XCTAssertNil(loaded.savedPlaylists[0].channels[1].groupTitle)
    }

    func testPersistenceRoundTripsDeviceAliases() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)

        var state = WallCastSavedState()
        state.deviceAliases = ["uuid:tv": "Living Room TV"]
        persistence.save(state)
        let loaded = persistence.load()

        XCTAssertEqual(loaded.deviceAliases["uuid:tv"], "Living Room TV")
    }

    @MainActor
    func testControllerSetsDeviceAliasAndPersists() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let renderer = device(id: "uuid:tv", manuallyAdded: false)

        controller.setAlias("Cinema TV", for: renderer)

        XCTAssertEqual(controller.displayName(for: renderer), "Cinema TV")
        XCTAssertEqual(persistence.load().deviceAliases["uuid:tv"], "Cinema TV")
    }

    @MainActor
    func testControllerClearsAliasWhenSetToFriendlyName() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let renderer = device(id: "uuid:tv", manuallyAdded: false)

        controller.setAlias("Cinema TV", for: renderer)
        XCTAssertEqual(controller.deviceAliases["uuid:tv"], "Cinema TV")

        controller.setAlias(renderer.friendlyName, for: renderer)
        XCTAssertNil(controller.deviceAliases["uuid:tv"])
        XCTAssertNil(persistence.load().deviceAliases["uuid:tv"])
    }

    func testPersistenceIgnoresCorruptData() {
        let store = MemoryStore()
        store.setData(Data("not json".utf8), forKey: "test")
        let persistence = WallCastPersistence(key: "test", store: store)

        XCTAssertEqual(persistence.load(), WallCastSavedState())
    }

    func testPersistenceClearRemovesState() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)

        persistence.save(WallCastSavedState(manualDevices: [device(id: "tv", manuallyAdded: true)]))
        persistence.clear()

        XCTAssertEqual(persistence.load(), WallCastSavedState())
    }

    @MainActor
    func testControllerLoadsSavedRecoveryState() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let manual = device(id: "manual-tv", manuallyAdded: true)
        persistence.save(WallCastSavedState(manualDevices: [manual], preferredRendererID: manual.id))

        let controller = CastController(persistence: persistence)

        XCTAssertEqual(controller.devices, [manual])
        XCTAssertEqual(controller.preferredRendererID, manual.id)
    }

    @MainActor
    func testControllerPersistsPreferredRenderer() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let controller = CastController(persistence: persistence)
        let renderer = device(id: "remembered-tv", manuallyAdded: false)

        controller.rememberRenderer(renderer)

        XCTAssertEqual(persistence.load().preferredRendererID, renderer.id)
    }

    @MainActor
    func testControllerRefreshKeepsManualDevicesAndRecordsSearchTargets() {
        let manual = device(id: "manual-tv", manuallyAdded: true)
        let discovered = device(id: "discovered-tv", manuallyAdded: false)
        let discoverer = FakeDiscoverer(searchTargets: ["renderer", "server"])
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: discoverer,
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        controller.devices = [manual, discovered]

        controller.refresh()

        XCTAssertTrue(discoverer.didStart)
        XCTAssertEqual(controller.devices, [manual])
        XCTAssertTrue(controller.isDiscovering)
        XCTAssertEqual(controller.diagnostics.searchTargets, ["renderer", "server"])
    }

    @MainActor
    func testControllerManualAddSuccessUpsertsDeviceAndPersistsRecoveryState() async {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let manual = device(id: "living-room-tv", manuallyAdded: true)
        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .success(manual)),
            castingSession: FakePlaybackSession()
        )

        await controller.addManually(address: "192.168.1.50")

        XCTAssertEqual(controller.devices, [manual])
        XCTAssertNil(controller.lastError)
        XCTAssertEqual(persistence.load().manualDevices, [manual])
        XCTAssertEqual(controller.diagnostics.events.last?.title, "Manual add succeeded")
    }

    @MainActor
    func testControllerManualAddFailureShowsPlainRecoveryCopy() async {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("no device"))),
            castingSession: FakePlaybackSession()
        )

        await controller.addManually(address: "192.168.1.51")

        XCTAssertEqual(
            controller.lastError,
            ManualAddCopy.failureMessage(for: "192.168.1.51")
        )
        XCTAssertEqual(controller.diagnostics.events.last?.title, "Manual add failed")
    }

    @MainActor
    func testControllerLocalFileCastUpdatesVisibleStateAndPreferredRenderer() async throws {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "test", store: store)
        let session = FakePlaybackSession()
        session.localFileTitle = "Vacation.mp4"
        let controller = CastController(
            persistence: persistence,
            openSubtitlesSettingsStore: MemoryOpenSubtitlesSettingsStore(),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let fileURL = URL(fileURLWithPath: "/tmp/Vacation.mp4")

        let succeeded = await controller.castLocalFile(fileURL, to: renderer)

        XCTAssertTrue(succeeded)
        XCTAssertEqual(session.localFileCasts, [fileURL])
        XCTAssertEqual(controller.nowCastingTitle, "Vacation.mp4")
        XCTAssertEqual(controller.selectedRenderer, renderer)
        XCTAssertEqual(controller.preferredRendererID, renderer.id)
        XCTAssertEqual(persistence.load().preferredRendererID, renderer.id)
        XCTAssertEqual(controller.subtitleSearchQuery, "Vacation")
        XCTAssertTrue(controller.subtitleSearchHasRun)
        XCTAssertEqual(controller.subtitleSearchError, OpenSubtitlesError.missingAPIKey.localizedDescription)
    }

    @MainActor
    func testControllerServerItemCastPreparesSubtitleQueryForVideoItem() async throws {
        let session = FakePlaybackSession()
        session.serverItemTitle = "NAS Movie"
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let item = MediaItem(
            id: "movie-1",
            parentID: "0",
            title: "NAS Movie",
            isContainer: false,
            resourceURL: URL(string: "http://nas.local/movie.mp4"),
            protocolInfo: "http-get:*:video/mp4:*",
            upnpClass: "object.item.videoItem"
        )

        let succeeded = await controller.castServerItem(item, to: renderer)

        XCTAssertTrue(succeeded)
        XCTAssertEqual(session.serverItemCasts, [item])
        XCTAssertEqual(controller.nowCastingTitle, "NAS Movie")
        XCTAssertEqual(controller.selectedRenderer, renderer)
        XCTAssertFalse(controller.subtitleSearchQuery.isEmpty)  // query prepared from title
        XCTAssertFalse(controller.subtitleSearchHasRun)          // no auto-search for server items
    }

    @MainActor
    func testControllerBestSubtitleResultSkipsNonDownloadableRows() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let linkOnly = OpenSubtitlesSubtitle(
            subtitleID: "link-only",
            language: "en",
            fileID: nil,
            fileName: "The.Show.S02E03.info",
            release: "The Show S02E03 info",
            downloadCount: 9_000,
            ratings: 10,
            points: 0,
            fromTrusted: true,
            hd: true,
            hearingImpaired: false,
            aiTranslated: false,
            machineTranslated: false,
            moviehashMatch: true,
            webpageURL: URL(string: "https://www.opensubtitles.com/subtitles/link-only"),
            score: 2_000
        )
        let downloadable = OpenSubtitlesSubtitle(
            subtitleID: "downloadable",
            language: "en",
            fileID: 123,
            fileName: "The.Show.S02E03.srt",
            release: "The Show S02E03",
            downloadCount: 10,
            ratings: 8,
            points: 0,
            fromTrusted: true,
            hd: false,
            hearingImpaired: false,
            aiTranslated: false,
            machineTranslated: false,
            moviehashMatch: false,
            webpageURL: nil,
            score: 1
        )

        controller.subtitleResults = [linkOnly, downloadable]

        XCTAssertEqual(controller.bestSubtitleResult?.id, downloadable.id)
    }

    @MainActor
    func testControllerLoadsOpenSubtitlesPasswordFromCredentialStore() {
        let settingsStore = MemoryOpenSubtitlesSettingsStore(settings: OpenSubtitlesSettings(
            apiKey: "api-key",
            username: "viewer"
        ))
        let credentialStore = MemoryOpenSubtitlesCredentialStore(passwords: ["viewer": "saved-password"])

        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            openSubtitlesSettingsStore: settingsStore,
            openSubtitlesCredentialStore: credentialStore,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        XCTAssertEqual(controller.openSubtitlesPassword, "saved-password")
    }

    @MainActor
    func testControllerSavesOpenSubtitlesPasswordWithSettings() {
        let credentialStore = MemoryOpenSubtitlesCredentialStore()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            openSubtitlesSettingsStore: MemoryOpenSubtitlesSettingsStore(),
            openSubtitlesCredentialStore: credentialStore,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        controller.updateOpenSubtitlesSettings(
            OpenSubtitlesSettings(apiKey: "api-key", username: "viewer"),
            password: "new-password"
        )

        XCTAssertEqual(controller.openSubtitlesPassword, "new-password")
        XCTAssertEqual(credentialStore.passwords["viewer"], "new-password")
        XCTAssertEqual(controller.openSubtitlesSettings.username, "viewer")
    }

    @MainActor
    func testControllerDeletesPreviousOpenSubtitlesPasswordWhenUsernameChanges() {
        let settingsStore = MemoryOpenSubtitlesSettingsStore(settings: OpenSubtitlesSettings(
            apiKey: "api-key",
            username: "old-viewer"
        ))
        let credentialStore = MemoryOpenSubtitlesCredentialStore(passwords: [
            "old-viewer": "old-password",
        ])
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            openSubtitlesSettingsStore: settingsStore,
            openSubtitlesCredentialStore: credentialStore,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        controller.updateOpenSubtitlesSettings(
            OpenSubtitlesSettings(apiKey: "api-key", username: "new-viewer"),
            password: "new-password"
        )

        XCTAssertNil(credentialStore.passwords["old-viewer"])
        XCTAssertEqual(credentialStore.passwords["new-viewer"], "new-password")
        XCTAssertEqual(controller.openSubtitlesPassword, "new-password")
    }

    @MainActor
    func testControllerDeletesOpenSubtitlesPasswordWhenCleared() {
        let credentialStore = MemoryOpenSubtitlesCredentialStore(passwords: ["viewer": "saved-password"])
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            openSubtitlesSettingsStore: MemoryOpenSubtitlesSettingsStore(),
            openSubtitlesCredentialStore: credentialStore,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        controller.updateOpenSubtitlesSettings(
            OpenSubtitlesSettings(apiKey: "api-key", username: "viewer"),
            password: ""
        )

        XCTAssertEqual(controller.openSubtitlesPassword, "")
        XCTAssertNil(credentialStore.passwords["viewer"])
    }

    @MainActor
    func testControllerRejectsUnplayableServerItemBeforeSessionCall() async throws {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let item = MediaItem(
            id: "broken",
            parentID: "0",
            title: "Broken",
            isContainer: false,
            resourceURL: nil,
            protocolInfo: nil,
            upnpClass: "object.item.videoItem"
        )

        let succeeded = await controller.castServerItem(item, to: renderer)

        XCTAssertFalse(succeeded)
        XCTAssertEqual(controller.lastError, "This item has no playable resource URL.")
        XCTAssertTrue(session.serverItemCasts.isEmpty)
        XCTAssertEqual(controller.diagnostics.events.last?.title, "Server item cast failed")
    }

    @MainActor
    func testControllerShowsReconnectRecoveryWhenPlaybackPollingFails() async throws {
        let session = FakePlaybackSession()
        session.localFileTitle = "Movie.mp4"
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)

        let succeeded = await controller.castLocalFile(URL(fileURLWithPath: "/tmp/Movie.mp4"), to: renderer)
        session.emit(PlaybackState(transportState: "PLAYING", position: 42))
        session.failPlayback(error: WallCastError.badResponse("connection reset"))

        XCTAssertTrue(succeeded)
        XCTAssertEqual(controller.playbackRecovery?.resumePosition, 42)
        XCTAssertEqual(controller.lastError, "Connection to \(renderer.friendlyName) was interrupted.")
        XCTAssertEqual(controller.diagnostics.events.last?.title, "Playback connection interrupted")
    }

    @MainActor
    func testControllerReconnectsCurrentCastNearLastKnownPosition() async throws {
        let session = FakePlaybackSession()
        session.localFileTitle = "Movie.mp4"
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)

        _ = await controller.castLocalFile(URL(fileURLWithPath: "/tmp/Movie.mp4"), to: renderer)
        session.emit(PlaybackState(transportState: "PLAYING", position: 42))
        session.failPlayback(error: WallCastError.badResponse("connection reset"))

        let resumed = await controller.resumePlayback()

        XCTAssertTrue(resumed)
        XCTAssertEqual(session.resumePositions, [42])
        XCTAssertEqual(controller.nowCastingTitle, "Movie.mp4")
        XCTAssertNil(controller.lastError)
        XCTAssertNil(controller.playbackRecovery)
    }

    @MainActor
    func testControllerAdvancesQueuedFileWhenRendererReportsStopped() async throws {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            openSubtitlesSettingsStore: MemoryOpenSubtitlesSettingsStore(),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let first = URL(fileURLWithPath: "/tmp/first.mp4")
        let second = URL(fileURLWithPath: "/tmp/second.mp4")
        session.localFileTitles[first] = "First"
        session.localFileTitles[second] = "Second"

        let succeeded = await controller.castLocalFiles([first, second], to: renderer)
        session.emit(PlaybackState(transportState: "PLAYING"))
        session.emit(PlaybackState(transportState: "STOPPED"))
        await waitUntil { session.localFileCasts.count == 2 }

        XCTAssertTrue(succeeded)
        XCTAssertEqual(session.localFileCasts, [first, second])
        XCTAssertEqual(controller.nowCastingTitle, "Second")
        XCTAssertTrue(controller.playbackQueue.isEmpty)
    }

    @MainActor
    func testControllerPhotoSlideshowTimerAdvancesNextPhoto() async throws {
        let session = FakePlaybackSession()
        let sleeper = ManualSlideshowSleeper()
        defer { sleeper.resumeAll() }
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session,
            slideshowSleeper: sleeper
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let first = URL(fileURLWithPath: "/tmp/first.jpg")
        let second = URL(fileURLWithPath: "/tmp/second.png")
        session.localFileTitles[first] = "First Photo"
        session.localFileTitles[second] = "Second Photo"

        let succeeded = await controller.castLocalFiles([first, second], to: renderer)
        await waitUntil { sleeper.pendingSleepCount == 1 }

        XCTAssertTrue(succeeded)
        XCTAssertEqual(session.localFileCasts, [first])
        XCTAssertEqual(controller.photoSlideshowPositionLabel, "Photo 1 of 2")
        XCTAssertEqual(sleeper.requestedIntervals, [PhotoSlideshow.defaultInterval])

        sleeper.resumeNext()
        await waitUntil { session.localFileCasts.count == 2 && sleeper.pendingSleepCount == 1 }

        XCTAssertEqual(session.localFileCasts, [first, second])
        XCTAssertEqual(controller.nowCastingTitle, "Second Photo")
        XCTAssertEqual(controller.photoSlideshowPositionLabel, "Photo 2 of 2")
        XCTAssertTrue(controller.visibleQueueEntries.isEmpty)
    }

    @MainActor
    func testControllerStopCancelsPendingPhotoSlideshowTimer() async throws {
        let session = FakePlaybackSession()
        let sleeper = ManualSlideshowSleeper()
        defer { sleeper.resumeAll() }
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session,
            slideshowSleeper: sleeper
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let first = URL(fileURLWithPath: "/tmp/first.jpg")
        let second = URL(fileURLWithPath: "/tmp/second.jpg")

        let succeeded = await controller.castLocalFiles([first, second], to: renderer)
        await waitUntil { sleeper.pendingSleepCount == 1 }
        controller.stop()
        sleeper.resumeNext()
        await Task.yield()

        XCTAssertTrue(succeeded)
        XCTAssertEqual(session.localFileCasts, [first])
        XCTAssertTrue(controller.nowCastingTitle.isEmpty)
        XCTAssertFalse(controller.photoSlideshow.isEnabled)
    }

    @MainActor
    func testCastRemoteLinkCastsToRendererWhenIdle() async {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        controller.devices = [device(id: "living-room-tv", manuallyAdded: false)]

        controller.castRemoteLink("https://example.com/clip.mp4")
        await waitUntil { session.remoteURLCasts.count == 1 }

        XCTAssertEqual(session.remoteURLCasts.first?.absoluteString, "https://example.com/clip.mp4")
    }

    @MainActor
    func testCastRemoteLinkEnqueuesWhileSomethingIsCasting() async {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        controller.devices = [renderer]
        _ = await controller.castLocalFile(URL(fileURLWithPath: "/tmp/a.mp4"), to: renderer)

        controller.castRemoteLink("https://example.com/clip.mp4")

        XCTAssertEqual(controller.playbackQueue.count, 1)
        XCTAssertTrue(session.remoteURLCasts.isEmpty)
    }

    @MainActor
    func testCastRemoteLinkRejectsNonStreamableURL() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        controller.castRemoteLink("ftp://example.com/x.mp4")

        XCTAssertNotNil(controller.lastError)
    }

    @MainActor func testCastRemoteLinkRejectsYouTubeURL() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        for url in ["https://youtube.com/watch?v=abc",
                    "https://youtu.be/abc",
                    "https://www.youtube.com/watch?v=xyz",
                    "https://netflix.com/title/123"] {
            controller.castRemoteLink(url)
            XCTAssertNotNil(controller.lastError, "Expected error for \(url)")
        }
    }

    @MainActor
    func testAutocastResumesWhenRememberedRendererReappears() async {
        let session = FakePlaybackSession()
        let renderer = device(id: "tv", manuallyAdded: true)
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .success(renderer)),
            castingSession: session
        )
        controller.playbackRecovery = PlaybackRecovery(rendererID: "tv", rendererName: "TV", resumePosition: 30)

        await controller.addManually(address: "10.0.0.7")
        await waitUntil { !session.resumePositions.isEmpty }

        XCTAssertEqual(session.resumePositions.first, 30)
    }

    @MainActor
    func testPlayQueueEntryJumpsToSelectedUpcomingItem() async throws {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )
        let renderer = device(id: "living-room-tv", manuallyAdded: false)
        let a = URL(fileURLWithPath: "/tmp/a.mp4")
        let b = URL(fileURLWithPath: "/tmp/b.mp4")
        let c = URL(fileURLWithPath: "/tmp/c.mp4")
        session.localFileTitles = [a: "A", b: "B", c: "C"]
        _ = await controller.castLocalFiles([a, b, c], to: renderer)

        let cEntry = try XCTUnwrap(controller.playbackQueue.entries.first { $0.title == "c" })
        controller.playQueueEntry(cEntry.id)
        await waitUntil { controller.nowCastingTitle == "C" }

        XCTAssertEqual(controller.nowCastingTitle, "C")
        XCTAssertTrue(controller.playbackQueue.isEmpty)
    }

    @MainActor
    func testJamToggleConfiguresSessionAndEnqueuesIncomingLinks() async {
        let session = FakePlaybackSession()
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: session
        )

        controller.setJamEnabled(true)
        XCTAssertTrue(controller.jamEnabled)
        XCTAssertFalse(controller.jamCode.isEmpty)
        XCTAssertEqual(session.jamCode, controller.jamCode)
        XCTAssertEqual(controller.jamJoinURL, session.jamJoinURL)

        session.jamEnqueue?(URL(string: "https://host.tv/jammed.mp4")!)
        await waitUntil { controller.playbackQueue.entries.contains { $0.title == "jammed" } }
        XCTAssertTrue(controller.playbackQueue.entries.contains { $0.title == "jammed" })

        controller.setJamEnabled(false)
        XCTAssertNil(session.jamCode)
        XCTAssertTrue(controller.jamCode.isEmpty)
        XCTAssertNil(controller.jamJoinURL)
    }

    @MainActor
    func testCastRemoteLinkImportsPastedPlaylistIntoUpNext() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        controller.castRemoteLink("""
        #EXTM3U
        #EXTINF:-1,News One
        http://host.tv/news.m3u8
        #EXTINF:-1,Sports HD
        https://host.tv/sports.m3u8
        """)

        // Idle with no renderer: every channel lands in Up Next, names preserved.
        XCTAssertEqual(controller.playbackQueue.entries.map(\.title), ["News One", "Sports HD"])
    }

    @MainActor func testCastRemoteLinkAcceptsDotM3UURL() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        // .m3u URL should go to async fetch path — no immediate error
        controller.castRemoteLink("http://iptv.example.com/playlist.m3u")
        XCTAssertNil(controller.lastError)
        XCTAssertTrue(controller.playbackQueue.isEmpty)
    }

    @MainActor
    func testCastRemoteLinkRejectsNonLinkNonPlaylistText() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        controller.castRemoteLink("just some words")
        XCTAssertTrue(controller.playbackQueue.isEmpty)
        XCTAssertNotNil(controller.lastError)
    }

    @MainActor func testMovePlaylists() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let url = URL(string: "http://a.test/stream.m3u8")!
        controller.savePlaylist(name: "Alpha", sourceURL: nil, channels: [.init(title: "A", url: url)])
        controller.savePlaylist(name: "Beta",  sourceURL: nil, channels: [.init(title: "B", url: url)])
        XCTAssertEqual(controller.savedPlaylists.map(\.name), ["Alpha", "Beta"])
        controller.movePlaylists(from: IndexSet(integer: 1), to: 0)
        XCTAssertEqual(controller.savedPlaylists.map(\.name), ["Beta", "Alpha"])
    }

    @MainActor func testSaveQueueAsPlaylist() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let url = URL(string: "http://example.com/video.mp4")!
        controller.enqueueItems([PlaybackQueueEntry(remoteURL: url, title: "Video")])
        let saved = controller.saveQueueAsPlaylist(name: "My Queue")
        XCTAssertEqual(saved, 1)
        XCTAssertEqual(controller.savedPlaylists.count, 1)
        XCTAssertEqual(controller.savedPlaylists[0].name, "My Queue")
        XCTAssertEqual(controller.savedPlaylists[0].channels[0].url, url)
    }

    @MainActor func testSaveQueueAsPlaylistSkipsLocalFiles() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let local = URL(fileURLWithPath: "/tmp/movie.mp4")
        controller.enqueueItems([PlaybackQueueEntry(localFile: local)])
        let saved = controller.saveQueueAsPlaylist(name: "Only Local")
        XCTAssertEqual(saved, 0)
        XCTAssertTrue(controller.savedPlaylists.isEmpty)
    }

    // MARK: - Pinned (configured) device

    @MainActor
    func testTogglePinPinsAndUnpinsDevice() {
        let controller = CastController(
            persistence: WallCastPersistence(key: "pin-test", store: MemoryStore()),
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let tv = device(id: "cc-living-room-tv-2", manuallyAdded: false)

        XCTAssertFalse(controller.isPinned(tv))
        controller.togglePin(for: tv)
        XCTAssertTrue(controller.isPinned(tv))
        controller.togglePin(for: tv)
        XCTAssertFalse(controller.isPinned(tv))
    }

    func testPinnedIDsRoundTripThroughPersistence() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "pin-test", store: store)

        var state = WallCastSavedState()
        state.pinnedDeviceIDs = ["cc-living-room-tv-2", "uuid:bedroom-tv"]
        persistence.save(state)

        XCTAssertEqual(persistence.load().pinnedDeviceIDs, ["cc-living-room-tv-2", "uuid:bedroom-tv"])
    }

    @MainActor
    func testControllerLoadsPinnedIDsFromPersistence() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "pin-test", store: store)
        var state = WallCastSavedState()
        state.pinnedDeviceIDs = ["cc-living-room-tv-2"]
        persistence.save(state)

        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )

        let tv = device(id: "cc-living-room-tv-2", manuallyAdded: false)
        XCTAssertTrue(controller.isPinned(tv))
    }

    @MainActor
    func testTogglePinPersistsImmediately() {
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "pin-test", store: store)
        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        let tv = device(id: "cc-living-room-tv-2", manuallyAdded: false)

        controller.togglePin(for: tv)

        XCTAssertTrue(persistence.load().pinnedDeviceIDs.contains("cc-living-room-tv-2"))
    }

    @MainActor
    private func waitUntil(
        _ condition: @escaping () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        for _ in 0..<50 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for condition", file: file, line: line)
    }

    @MainActor
    func testCastLinkFallsBackToChromecastWhenNoDLNARenderer() {
        // Hardware-test regression: with only a Chromecast on the LAN, Cast a Link
        // parked the entry in Up Next and errored "Add a TV or projector first" even
        // though castViaChromecast exists. It must route to the Chromecast instead.
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "chromecast-fallback", store: store)
        let controller = CastController(
            persistence: persistence,
            discoverer: FakeDiscoverer(),
            deviceProbe: FakeDeviceProbe(result: .failure(WallCastError.badResponse("unused"))),
            castingSession: FakePlaybackSession()
        )
        controller.setDiscoveredChromecastsForTesting([
            ChromecastDevice(id: "cc-1", friendlyName: "Living Room TV",
                             model: "Chromecast", serviceName: "Living-Room-TV._googlecast._tcp")
        ])

        controller.castRemoteLink("https://example.com/movie.mp4")

        XCTAssertNil(controller.lastError, "a discovered Chromecast is a valid cast target")
        XCTAssertTrue(controller.upNext.queue.entries.isEmpty,
                      "the entry should route to the Chromecast, not park in Up Next")
    }

    private final class FakeDiscoverer: DeviceDiscovering {
        var onLocation: ((URL) -> Void)?
        let searchTargets: [String]
        var didStart = false
        var didStop = false

        init(searchTargets: [String] = ["ssdp:all"]) {
            self.searchTargets = searchTargets
        }

        func start() throws {
            didStart = true
        }

        func stop() {
            didStop = true
        }
    }

    private struct FakeDeviceProbe: DeviceProbing {
        let result: Result<DLNADevice, Error>

        func probe(address: String) async throws -> DLNADevice {
            try result.get()
        }
    }

    @MainActor
    private final class FakePlaybackSession: PlaybackSessioning {
        var onPlaybackUpdate: ((PlaybackState) -> Void)?
        var onPlaybackFailure: ((Error) -> Void)?
        var renderer: DLNADevice?
        var localFileTitle = "Local File"
        var serverItemTitle = "Server Item"
        var localFileTitles: [URL: String] = [:]
        var localFileCasts: [URL] = []
        var serverItemCasts: [MediaItem] = []
        var remoteURLCasts: [URL] = []
        var resumePositions: [TimeInterval] = []
        var didCleanup = false

        func castLocalFile(_ fileURL: URL, to renderer: DLNADevice) async throws -> String {
            self.renderer = renderer
            localFileCasts.append(fileURL)
            return localFileTitles[fileURL] ?? localFileTitle
        }

        func castServerItem(_ item: MediaItem, to renderer: DLNADevice) async throws -> String {
            self.renderer = renderer
            serverItemCasts.append(item)
            return serverItemTitle
        }

        func castRemoteURL(_ url: URL, to renderer: DLNADevice) async throws -> String {
            self.renderer = renderer
            remoteURLCasts.append(url)
            return localFileTitles[url] ?? url.lastPathComponent
        }

        var jamCode: String?
        var jamEnqueue: ((URL) -> Void)?
        var jamJoinURL: URL? = URL(string: "http://127.0.0.1:8000/jam")
        func serveLocalFile(_ fileURL: URL) throws -> URL { fileURL }
        func registerSubtitleWebVTT(_ text: String) throws -> URL { URL(string: "http://127.0.0.1:8000/sub.vtt")! }

        func setJam(code: String?, onEnqueue: ((URL) -> Void)?) {
            jamCode = code
            jamEnqueue = onEnqueue
        }

        func applySubtitleFile(_ fileURL: URL) async throws -> String {
            fileURL.lastPathComponent
        }

        func resumeCurrentCast(at position: TimeInterval) async throws -> String {
            resumePositions.append(position)
            return localFileTitle
        }

        func play() async throws {}
        func pause() async throws {}
        func stop() { renderer = nil }
        func seek(to seconds: TimeInterval) async throws {}
        func setVolume(_ volume: Int) async throws {}
        func setMute(_ muted: Bool) async throws {}
        func startPolling(renderer: DLNADevice) { self.renderer = renderer }
        func stopPolling() {}

        func cleanup() {
            didCleanup = true
            renderer = nil
        }

        func emit(_ state: PlaybackState) {
            onPlaybackUpdate?(state)
        }

        func failPlayback(error: Error) {
            onPlaybackFailure?(error)
        }
    }

    private final class ManualSlideshowSleeper: SlideshowSleeping {
        private var continuations: [CheckedContinuation<Void, Never>] = []
        private(set) var requestedIntervals: [TimeInterval] = []

        var pendingSleepCount: Int { continuations.count }

        func sleep(for seconds: TimeInterval) async {
            requestedIntervals.append(seconds)
            await withCheckedContinuation { continuation in
                continuations.append(continuation)
            }
        }

        func resumeNext() {
            guard !continuations.isEmpty else { return }
            continuations.removeFirst().resume()
        }

        func resumeAll() {
            while !continuations.isEmpty {
                resumeNext()
            }
        }
    }

    private final class MemoryOpenSubtitlesSettingsStore: OpenSubtitlesSettingsStore {
        private var settings = OpenSubtitlesSettings()

        init(settings: OpenSubtitlesSettings = OpenSubtitlesSettings()) {
            self.settings = settings
        }

        func load() -> OpenSubtitlesSettings {
            settings
        }

        func save(_ settings: OpenSubtitlesSettings) {
            self.settings = settings
        }
    }

    private final class MemoryOpenSubtitlesCredentialStore: OpenSubtitlesCredentialStore {
        var passwords: [String: String]

        init(passwords: [String: String] = [:]) {
            self.passwords = passwords
        }

        func loadPassword(for username: String) -> String {
            passwords[username] ?? ""
        }

        func savePassword(_ password: String, for username: String) throws {
            passwords[username] = password
        }

        func deletePassword(for username: String) throws {
            passwords.removeValue(forKey: username)
        }
    }
}

final class WallMapperManifestTests: XCTestCase {
    func testManifestDecodesWallsCategoriesCountsAndRelativeMaskPaths() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let mask = directory.appendingPathComponent("walls/living/windows/a.png")
        try FileManager.default.createDirectory(
            at: mask.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("png".utf8).write(to: mask)
        let manifestURL = directory.appendingPathComponent("manifest.json")
        let json = """
        {
          "studio": { "doors": [] },
          "living": { "windows": ["walls/living/windows/a.png", "  "] }
        }
        """

        let manifest = try WallMapperManifest.decode(
            data: Data(json.utf8),
            sourceURL: manifestURL
        )

        XCTAssertEqual(manifest.displayName, "manifest.json")
        XCTAssertEqual(manifest.summary, "2 walls, 1 mask")
        XCTAssertEqual(manifest.walls.map(\.name), ["living", "studio"])
        XCTAssertEqual(manifest.walls[0].categories[0].name, "windows")
        XCTAssertEqual(manifest.walls[0].categories[0].availableMaskURLs, [mask])
        XCTAssertEqual(manifest.walls[1].categories[0].countLabel, "No masks")
    }

    func testManifestKeepsMissingMasksAsUnavailableInsteadOfFailingImport() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifestURL = directory.appendingPathComponent("manifest.json")
        let json = #"{"living":{"windows":["missing.png"]}}"#

        let manifest = try WallMapperManifest.decode(
            data: Data(json.utf8),
            sourceURL: manifestURL
        )

        let category = manifest.walls[0].categories[0]
        XCTAssertEqual(category.countLabel, "1 mask, 1 unavailable")
        XCTAssertTrue(category.availableMaskURLs.isEmpty)
        XCTAssertEqual(manifest.unavailableMaskCount, 1)
    }

    func testManifestCanResolveMissingRelativeMasksAgainstChosenFolder() throws {
        let manifestDirectory = try makeTemporaryDirectory()
        let chosenDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: manifestDirectory)
            try? FileManager.default.removeItem(at: chosenDirectory)
        }
        let mask = chosenDirectory.appendingPathComponent("walls/living/windows/a.png")
        try FileManager.default.createDirectory(
            at: mask.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("png".utf8).write(to: mask)
        let manifestURL = manifestDirectory.appendingPathComponent("manifest.json")
        let json = #"{"living":{"windows":["walls/living/windows/a.png"]}}"#
        let manifest = try WallMapperManifest.decode(
            data: Data(json.utf8),
            sourceURL: manifestURL
        )

        let resolved = manifest.resolvingMasks(relativeTo: chosenDirectory)

        XCTAssertEqual(resolved.availableMaskCount, 1)
        XCTAssertEqual(resolved.walls[0].categories[0].availableMaskURLs, [mask])
    }

    func testManifestRejectsNoWallCategories() {
        XCTAssertThrowsError(try WallMapperManifest.decode(data: Data(#"{"living":{}}"#.utf8))) { error in
            XCTAssertEqual(error as? WallMapperManifestError, .empty)
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

final class NowPlayingVisibilityTests: XCTestCase {
    func testIdleShowsOnlyPrimaryCastAction() {
        let visibility = makeVisibility(hasActiveCast: false)

        XCTAssertFalse(visibility.showsPlaybackControls)
        XCTAssertFalse(visibility.showsTimedMediaControls)
        XCTAssertFalse(visibility.showsSubtitleSection)
    }

    func testVideoWithSubtitleQueryShowsSubtitleSection() {
        let visibility = makeVisibility(
            hasActiveCast: true,
            hasSubtitleQuery: true
        )

        XCTAssertTrue(visibility.showsPlaybackControls)
        XCTAssertTrue(visibility.showsTimedMediaControls)
        XCTAssertTrue(visibility.showsSubtitleSection)
    }

    func testVideoWithoutSubtitleStateHidesSubtitleSection() {
        let visibility = makeVisibility(hasActiveCast: true)

        XCTAssertTrue(visibility.showsPlaybackControls)
        XCTAssertTrue(visibility.showsTimedMediaControls)
        XCTAssertFalse(visibility.showsSubtitleSection)
    }

    func testPhotoPlaybackHidesVideoOnlyControls() {
        let visibility = makeVisibility(
            hasActiveCast: true,
            isShowingPhoto: true,
            hasSubtitleQuery: true
        )

        XCTAssertTrue(visibility.showsPlaybackControls)
        XCTAssertFalse(visibility.showsTimedMediaControls)
        XCTAssertFalse(visibility.showsSubtitleSection)
    }

    private func makeVisibility(
        hasActiveCast: Bool,
        isShowingPhoto: Bool = false,
        hasSubtitleQuery: Bool = false,
        hasSubtitleResults: Bool = false,
        hasSubtitleError: Bool = false,
        hasLoadedSubtitle: Bool = false,
        isSearchingSubtitles: Bool = false,
        isLoadingSubtitle: Bool = false
    ) -> NowPlayingVisibility {
        NowPlayingVisibility(
            hasActiveCast: hasActiveCast,
            isShowingPhoto: isShowingPhoto,
            hasSubtitleQuery: hasSubtitleQuery,
            hasSubtitleResults: hasSubtitleResults,
            hasSubtitleError: hasSubtitleError,
            hasLoadedSubtitle: hasLoadedSubtitle,
            isSearchingSubtitles: isSearchingSubtitles,
            isLoadingSubtitle: isLoadingSubtitle
        )
    }
}

final class WallMapperProjectReviewStateTests: XCTestCase {
    func testProjectRequiresFolderWhenAnyFileIsMissing() {
        let state = WallMapperProjectReviewState(
            wallCount: 1,
            maskCount: 2,
            availableMaskCount: 1,
            unavailableMaskCount: 1
        )

        XCTAssertTrue(state.showsChooseFolder)
        XCTAssertEqual(state.summary, "1 wall, 1 file ready, 1 missing")
    }

    func testProjectWithAllFilesReadyDoesNotNeedFolderRepair() {
        let state = WallMapperProjectReviewState(
            wallCount: 2,
            maskCount: 4,
            availableMaskCount: 4,
            unavailableMaskCount: 0
        )

        XCTAssertFalse(state.showsChooseFolder)
        XCTAssertEqual(state.summary, "2 walls, 4 files ready")
    }

    func testCategoryCannotBeCastWhenNoFilesAreReady() {
        let state = WallMapperCategoryReviewState(
            maskCount: 2,
            availableMaskCount: 0,
            unavailableMaskCount: 2
        )

        XCTAssertFalse(state.canCast)
        XCTAssertEqual(state.subtitle, "0 ready, 2 missing")
    }

    func testWallAndCategoryCopyUsesFilesReadyLanguage() {
        let wall = WallMapperWallReviewState(
            maskCount: 3,
            availableMaskCount: 3,
            unavailableMaskCount: 0
        )
        let category = WallMapperCategoryReviewState(
            maskCount: 3,
            availableMaskCount: 3,
            unavailableMaskCount: 0
        )

        XCTAssertEqual(wall.footer, "3 ready")
        XCTAssertTrue(category.canCast)
        XCTAssertEqual(category.subtitle, "3 ready")
    }
}

final class RecoverySuggestionTests: XCTestCase {
    func testHomeSectionCopyUsesHumanLabels() {
        let visibleLabels = [
            HomeDeviceCopy.rendererSectionTitle,
            HomeDeviceCopy.serverSectionTitle,
            HomeDeviceCopy.otherSectionTitle,
            HomeDeviceCopy.serverQuickActionTitle,
            HomeDeviceCopy.localMediaReadySubtitle,
            HomeDeviceCopy.wallMapperReadySubtitle,
            HomeDeviceCopy.addedManuallyBadge,
        ]

        XCTAssertEqual(HomeDeviceCopy.rendererSectionTitle, "Cast to a TV or Projector")
        XCTAssertEqual(HomeDeviceCopy.serverSectionTitle, "Browse Shared Media")
        XCTAssertEqual(HomeDeviceCopy.otherSectionTitle, "Other Network Devices")
        XCTAssertEqual(HomeDeviceCopy.serverQuickActionTitle, "Browse Shared Media")
        XCTAssertEqual(HomeDeviceCopy.serverCountSubtitle(2), "2 libraries found")

        for label in visibleLabels {
            XCTAssertFalse(label.localizedCaseInsensitiveContains("UPnP"), label)
            XCTAssertFalse(label.localizedCaseInsensitiveContains("renderer"), label)
            XCTAssertFalse(label.localizedCaseInsensitiveContains("media server"), label)
            XCTAssertFalse(label.localizedCaseInsensitiveContains("backend"), label)
            XCTAssertFalse(label.contains("("), label)
            XCTAssertFalse(label.contains(")"), label)
        }
    }

    func testManualAddCopyUsesHumanAddressInstructions() {
        let visibleCopy = [
            ManualAddCopy.title,
            ManualAddCopy.placeholder,
            ManualAddCopy.message,
            ManualAddCopy.failureMessage,
        ]

        XCTAssertEqual(ManualAddCopy.title, "Add TV Manually")
        XCTAssertEqual(ManualAddCopy.placeholder, "TV IP address, like 192.168.1.50")
        XCTAssertTrue(ManualAddCopy.failureMessage.contains("Check the IP address"))

        for copy in visibleCopy {
            XCTAssertFalse(copy.localizedCaseInsensitiveContains("UPnP"), copy)
            XCTAssertFalse(copy.localizedCaseInsensitiveContains("description URL"), copy)
        }
    }

    func testSubtitleCopyUsesActionLabels() {
        XCTAssertEqual(SubtitleCopy.useBestMatch, "Use Best Match")
        XCTAssertEqual(SubtitleCopy.chooseSubtitleFile, "Choose Subtitle File")
        XCTAssertEqual(SubtitleCopy.searchFromVideoName, "Search from video name")
        XCTAssertEqual(SubtitleCopy.includeHearingImpaired, "Include hearing-impaired subtitles")
        XCTAssertEqual(SubtitleCopy.includeMachineTranslated, "Include machine-translated subtitles")
    }

    func testDiscoveryFailureGivesPlainSearchAndManualActions() {
        let suggestion = RecoverySuggestion.make(
            from: "Could not start network discovery: local network permission denied",
            context: .global
        )

        XCTAssertEqual(suggestion.title, "No devices found")
        XCTAssertEqual(
            suggestion.message,
            "Make sure your TV or projector is on and connected to the same Wi-Fi as this device."
        )
        XCTAssertEqual(suggestion.actionTitle, "Search Again")
        XCTAssertEqual(suggestion.action, .searchAgain)
        XCTAssertEqual(suggestion.secondaryActionTitle, "Add TV Manually")
        XCTAssertEqual(suggestion.secondaryAction, .addByIP)
    }

    func testCastLinkWithNoRendererExplainsInsteadOfGenericTryAgain() {
        // Hardware-test regression: casting a link with zero discovered renderers set
        // "Add a TV or projector first, then cast your link", which fell through to the
        // generic "Something needs attention". It must now map to an actionable recovery.
        let suggestion = RecoverySuggestion.make(
            from: "Add a TV or projector first, then cast your link.",
            context: .global
        )

        XCTAssertEqual(suggestion.title, "No TV or projector yet")
        XCTAssertNotEqual(suggestion.title, "Something needs attention")
        XCTAssertEqual(suggestion.action, .searchAgain)
        XCTAssertEqual(suggestion.secondaryAction, .addByIP)
    }

    func testUnrecognizedErrorShowsRawMessageNotVagueTryAgain() {
        // Hardware-test regression: an unmapped error ("Chromecast connect: …")
        // showed only "Try again", hiding the actual cause from the user.
        let suggestion = RecoverySuggestion.make(
            from: "Chromecast connect: something specific went wrong.",
            context: .global
        )

        XCTAssertTrue(
            suggestion.message.contains("Chromecast connect: something specific went wrong."),
            "the raw error text must reach the user, not be replaced by a vague 'try again'"
        )
    }

    func testManualAddFailureAvoidsProtocolJargonInTitle() {
        let suggestion = RecoverySuggestion.make(
            from: "No UPnP device description found at 192.168.1.50.",
            context: .global
        )

        XCTAssertEqual(suggestion.title, "Could not add device")
        XCTAssertTrue(suggestion.message.contains("Check the IP address"))
        XCTAssertTrue(suggestion.message.contains("setup URL"))
        XCTAssertFalse(suggestion.message.localizedCaseInsensitiveContains("UPnP"))
        XCTAssertFalse(suggestion.message.localizedCaseInsensitiveContains("description URL"))
        XCTAssertEqual(suggestion.action, .addByIP)
        XCTAssertEqual(suggestion.secondaryAction, .searchAgain)
    }

    func testCastFailurePointsToDiagnosticsWithoutRawSoapCopy() {
        let suggestion = RecoverySuggestion.make(
            from: "Device rejected the command: SOAP fault 714",
            context: .global
        )

        XCTAssertEqual(suggestion.title, "Could not reach the TV")
        XCTAssertFalse(suggestion.message.localizedCaseInsensitiveContains("SOAP"))
        XCTAssertEqual(suggestion.actionTitle, "Diagnostics")
        XCTAssertEqual(suggestion.action, .openDiagnostics)
    }

    func testInterruptedPlaybackOffersReconnect() {
        let suggestion = RecoverySuggestion.make(
            from: "Connection to Living Room TV was interrupted.",
            context: .global
        )

        XCTAssertEqual(suggestion.title, "Connection interrupted")
        XCTAssertEqual(suggestion.message, "Reconnect to the TV and resume near the last known position.")
        XCTAssertEqual(suggestion.actionTitle, "Reconnect")
        XCTAssertEqual(suggestion.action, .resumePlayback)
        XCTAssertEqual(suggestion.secondaryActionTitle, "Diagnostics")
        XCTAssertEqual(suggestion.secondaryAction, .openDiagnostics)
    }

    func testServerBrowseFailureOffersRetry() {
        let suggestion = RecoverySuggestion.make(
            from: "Unexpected response from device: Browse returned no Result",
            context: .serverBrowse
        )

        XCTAssertEqual(suggestion.title, "Could not open this media library")
        XCTAssertEqual(suggestion.actionTitle, "Try Again")
        XCTAssertEqual(suggestion.action, .retry)
    }

    func testSubtitleMissingKeyOffersSettingsAndLocalFallback() {
        let suggestion = RecoverySuggestion.make(
            from: OpenSubtitlesError.missingAPIKey.localizedDescription,
            context: .subtitleSearch
        )

        XCTAssertEqual(suggestion.title, "Could not load subtitles")
        XCTAssertEqual(suggestion.action, .openSubtitleSettings)
        XCTAssertEqual(suggestion.secondaryActionTitle, SubtitleCopy.chooseSubtitleFile)
        XCTAssertEqual(suggestion.secondaryAction, .loadLocalSubtitle)
    }
}

final class OpenSubtitlesFilenameTests: XCTestCase {
    func testFilenameSearchQueryKeepsTitleSeasonEpisodeAndYear() {
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "The.Show.S02E03.1080p.WEB-DL.x265"),
            "The Show S02E03"
        )
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "Movie.Title.2024.2160p.BluRay"),
            "Movie Title 2024"
        )
    }

    func testFilenameSearchQueryRemovesSceneReleaseNoise() {
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "[SubsPlease] The.Show.S02E03.1080p.WEB-DL.x265-GROUP"),
            "The Show S02E03"
        )
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "Movie.Title.2024.AMZN.WEB-DL.DDP5.1.H.264-GROUP"),
            "Movie Title 2024"
        )
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "Movie.Title.2024-GROUP"),
            "Movie Title 2024"
        )
        XCTAssertEqual(
            SubtitleSearch.query(fromFilename: "[REC].2007.720p.BluRay"),
            "REC 2007"
        )
    }

    func testSettingsNormalizeLanguagesForCacheFriendlyRequests() {
        let settings = OpenSubtitlesSettings(apiKey: "key", languages: "ES, en, es, fr")

        XCTAssertEqual(settings.normalizedLanguages, "en,es,fr")
    }

    func testSettingsDefaultToAutomaticFilenameSearchForOlderSavedData() throws {
        let data = Data(#"{"apiKey":"key","username":"user","languages":"en"}"#.utf8)

        let settings = try JSONDecoder().decode(OpenSubtitlesSettings.self, from: data)

        XCTAssertTrue(settings.autoSearchFilenames)
    }

    func testSettingsRoundTripAutomaticFilenameSearchPreference() throws {
        let settings = OpenSubtitlesSettings(apiKey: "key", autoSearchFilenames: false)

        let decoded = try JSONDecoder().decode(
            OpenSubtitlesSettings.self,
            from: try JSONEncoder().encode(settings)
        )

        XCTAssertFalse(decoded.autoSearchFilenames)
    }
}

final class OpenSubtitlesSearchPolicyTests: XCTestCase {
    func testAutomaticSearchBuildsQueryForVideoFilenames() {
        let url = URL(fileURLWithPath: "/tmp/The.Show.S02E03.1080p.WEB-DL.x265.mkv")

        let query = SubtitleSearch.automaticQuery(
            for: url,
            settings: OpenSubtitlesSettings(apiKey: "key")
        )

        XCTAssertEqual(query, "The Show S02E03")
    }

    func testAutomaticSearchSkipsDisabledPreferenceAndNonVideoFiles() {
        let movie = URL(fileURLWithPath: "/tmp/Movie.Title.2024.mp4")
        let image = URL(fileURLWithPath: "/tmp/Wall.png")

        XCTAssertNil(SubtitleSearch.automaticQuery(
            for: movie,
            settings: OpenSubtitlesSettings(apiKey: "key", autoSearchFilenames: false)
        ))
        XCTAssertNil(SubtitleSearch.automaticQuery(
            for: image,
            settings: OpenSubtitlesSettings(apiKey: "key")
        ))
    }
}

final class OpenSubtitlesRankingTests: XCTestCase {
    private func subtitle(
        id: String,
        fileName: String,
        release: String = "",
        downloads: Int = 0,
        rating: Double = 0,
        trusted: Bool = false,
        machine: Bool = false,
        hash: Bool = false
    ) -> OpenSubtitlesSubtitle {
        OpenSubtitlesSubtitle(
            subtitleID: id,
            language: "en",
            fileID: Int(id),
            fileName: fileName,
            release: release,
            downloadCount: downloads,
            ratings: rating,
            points: 0,
            fromTrusted: trusted,
            hd: false,
            hearingImpaired: false,
            aiTranslated: false,
            machineTranslated: machine,
            moviehashMatch: hash,
            webpageURL: nil,
            score: 0
        )
    }

    func testRankingPrefersExactTrustedHumanMatchesOverRawDownloads() {
        let exact = subtitle(
            id: "1",
            fileName: "The.Show.S02E03.srt",
            downloads: 50,
            rating: 8,
            trusted: true,
            hash: true
        )
        let popularMachine = subtitle(
            id: "2",
            fileName: "Different.Movie.srt",
            downloads: 10_000,
            rating: 10,
            machine: true
        )

        let ranked = SubtitleSearch.ranked([popularMachine, exact], query: "The Show S02E03")

        XCTAssertEqual(ranked.first?.id, exact.id)
    }
}

final class OpenSubtitlesClientTests: XCTestCase {
    private final class MockHTTPClient: HTTPClient {
        var request: URLRequest?
        var data: Data
        var statusCode: Int

        init(json: String, statusCode: Int = 200) {
            data = Data(json.utf8)
            self.statusCode = statusCode
        }

        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            self.request = request
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: nil
            )!
            return (data, response)
        }
    }

    private final class QueuedHTTPClient: HTTPClient {
        struct Response {
            let data: Data
            let statusCode: Int
        }

        var requests: [URLRequest] = []
        var responses: [Response]

        init(_ responses: [Response]) {
            self.responses = responses
        }

        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            requests.append(request)
            let response = responses.removeFirst()
            let urlResponse = HTTPURLResponse(
                url: request.url!,
                statusCode: response.statusCode,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response.data, urlResponse)
        }
    }

    func testSearchBuildsOfficialHeadersAndFilenameQuery() async throws {
        let http = MockHTTPClient(json: #"{"data":[]}"#)
        let client = OpenSubtitlesClient(
            baseURL: URL(string: "https://api.opensubtitles.com/api/v1")!,
            userAgent: "WallCast Tests v1.0",
            httpClient: http
        )

        _ = try await client.search(
            query: "The Show S02E03",
            settings: OpenSubtitlesSettings(apiKey: "user-key", languages: "ES, en")
        )

        let request = try XCTUnwrap(http.request)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Api-Key"), "user-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "WallCast Tests v1.0")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertEqual(request.url?.path, "/api/v1/subtitles")

        let queryItems = URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(values["query"], "the show s02e03")
        XCTAssertEqual(values["languages"], "en,es")
        XCTAssertEqual(values["machine_translated"], "exclude")
        XCTAssertEqual(values["hearing_impaired"], "include")
    }

    func testSearchUsesAuthenticatedBaseHostWhenSessionExists() async throws {
        let http = MockHTTPClient(json: #"{"data":[]}"#)
        let client = OpenSubtitlesClient(userAgent: "WallCast Tests v1.0", httpClient: http)
        let session = OpenSubtitlesSession(
            token: "jwt-token",
            baseURL: URL(string: "https://vip-api.opensubtitles.com/api/v1")!,
            allowedDownloads: nil,
            remainingDownloads: nil
        )

        _ = try await client.search(
            query: "The Show S02E03",
            settings: OpenSubtitlesSettings(apiKey: "user-key"),
            session: session
        )

        let request = try XCTUnwrap(http.request)
        XCTAssertEqual(request.url?.host, "vip-api.opensubtitles.com")
        XCTAssertEqual(request.url?.path, "/api/v1/subtitles")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer jwt-token")
    }

    func testSearchDecodesAndRanksResults() async throws {
        let json = """
        {
          "data": [
            {
              "attributes": {
                "subtitle_id": "200",
                "language": "en",
                "download_count": 100,
                "ratings": "7.5",
                "points": 3,
                "from_trusted": true,
                "hd": true,
                "hearing_impaired": false,
                "ai_translated": false,
                "machine_translated": false,
                "moviehash_match": false,
                "release": "The Show S02E03 WEB",
                "url": "https://www.opensubtitles.com/subtitles/200",
                "files": [
                  { "file_id": 123, "file_name": "The.Show.S02E03.srt" }
                ]
              }
            }
          ]
        }
        """
        let client = OpenSubtitlesClient(
            userAgent: "WallCast Tests v1.0",
            httpClient: MockHTTPClient(json: json)
        )

        let results = try await client.search(
            query: "The Show S02E03",
            settings: OpenSubtitlesSettings(apiKey: "user-key")
        )

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].subtitleID, "200")
        XCTAssertEqual(results[0].fileID, 123)
        XCTAssertEqual(results[0].qualityLabels, ["Trusted", "HD"])
        XCTAssertEqual(results[0].webpageURL?.absoluteString, "https://www.opensubtitles.com/subtitles/200")
        XCTAssertGreaterThan(results[0].score, 0)
    }

    func testMissingAPIKeyFailsBeforeNetwork() async {
        let http = MockHTTPClient(json: #"{"data":[]}"#)
        let client = OpenSubtitlesClient(httpClient: http)

        do {
            _ = try await client.search(query: "Movie", settings: OpenSubtitlesSettings())
            XCTFail("Expected missing API key")
        } catch {
            XCTAssertEqual(error.localizedDescription, OpenSubtitlesError.missingAPIKey.localizedDescription)
            XCTAssertNil(http.request)
        }
    }

    func testLoginBuildsAuthenticatedSessionFromReturnedBaseHost() async throws {
        let json = """
        {
          "token": "jwt-token",
          "base_url": "vip-api.opensubtitles.com",
          "user": { "allowed_downloads": 100, "remaining_downloads": 99 }
        }
        """
        let http = MockHTTPClient(json: json)
        let client = OpenSubtitlesClient(userAgent: "WallCast Tests v1.0", httpClient: http)

        let session = try await client.login(
            credentials: OpenSubtitlesCredentials(username: "user", password: "pass"),
            settings: OpenSubtitlesSettings(apiKey: "api-key")
        )

        let request = try XCTUnwrap(http.request)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/v1/login")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Api-Key"), "api-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "WallCast Tests v1.0")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(session.token, "jwt-token")
        XCTAssertEqual(session.baseURL.absoluteString, "https://vip-api.opensubtitles.com/api/v1")
        XCTAssertEqual(session.remainingDownloads, 99)
    }

    func testDownloadPostsFileIDWithBearerThenFetchesTemporaryLink() async throws {
        let linkJSON = """
        {
          "link": "https://dl.opensubtitles.com/download/file.srt",
          "file_name": "Episode.srt",
          "remaining_downloads": 98,
          "message": "quota ok"
        }
        """
        let http = QueuedHTTPClient([
            .init(data: Data(linkJSON.utf8), statusCode: 200),
            .init(data: Data("1\n00:00:01,000 --> 00:00:02,000\nHello\n".utf8), statusCode: 200),
        ])
        let client = OpenSubtitlesClient(userAgent: "WallCast Tests v1.0", httpClient: http)
        let subtitle = OpenSubtitlesSubtitle(
            subtitleID: "sub",
            language: "en",
            fileID: 123,
            fileName: "Episode",
            release: "Episode",
            downloadCount: 1,
            ratings: 0,
            points: 0,
            fromTrusted: false,
            hd: false,
            hearingImpaired: false,
            aiTranslated: false,
            machineTranslated: false,
            moviehashMatch: false,
            webpageURL: nil,
            score: 0
        )
        let session = OpenSubtitlesSession(
            token: "jwt-token",
            baseURL: URL(string: "https://api.opensubtitles.com/api/v1")!,
            allowedDownloads: nil,
            remainingDownloads: nil
        )

        let downloaded = try await client.download(
            subtitle,
            settings: OpenSubtitlesSettings(apiKey: "api-key"),
            session: session
        )

        XCTAssertEqual(http.requests.count, 2)
        XCTAssertEqual(http.requests[0].url?.path, "/api/v1/download")
        XCTAssertEqual(http.requests[0].value(forHTTPHeaderField: "Authorization"), "Bearer jwt-token")
        XCTAssertEqual(http.requests[0].value(forHTTPHeaderField: "Api-Key"), "api-key")
        XCTAssertEqual(http.requests[1].url?.absoluteString, "https://dl.opensubtitles.com/download/file.srt")
        XCTAssertEqual(downloaded.fileName, "Episode.srt")
        XCTAssertEqual(downloaded.remainingDownloads, 98)
        XCTAssertTrue(String(data: downloaded.data, encoding: .utf8)?.contains("Hello") ?? false)
    }
}

final class SRTShiftTests: XCTestCase {
    private static let sampleSRT = """
1
00:00:01,000 --> 00:00:03,500
Hello world

2
00:00:05,000 --> 00:00:07,000
Second line

"""

    func testZeroOffsetIsIdentity() {
        XCTAssertEqual(SRTShift.shift(Self.sampleSRT, by: 0), Self.sampleSRT)
    }

    func testPositiveOffset() {
        let shifted = SRTShift.shift(Self.sampleSRT, by: 1.0)
        XCTAssertTrue(shifted.contains("00:00:02,000 --> 00:00:04,500"))
        XCTAssertTrue(shifted.contains("00:00:06,000 --> 00:00:08,000"))
    }

    func testNegativeOffset() {
        let shifted = SRTShift.shift(Self.sampleSRT, by: -0.5)
        XCTAssertTrue(shifted.contains("00:00:00,500 --> 00:00:03,000"))
        XCTAssertTrue(shifted.contains("00:00:04,500 --> 00:00:06,500"))
    }

    func testClampsToZeroForEarlyTimestamps() {
        let srt = "1\n00:00:00,200 --> 00:00:01,000\nTest\n"
        let shifted = SRTShift.shift(srt, by: -2.0)
        XCTAssertTrue(shifted.contains("00:00:00,000 --> 00:00:00,000"))
    }

    func testPreservesNonTimestampLines() {
        let shifted = SRTShift.shift(Self.sampleSRT, by: 1.0)
        XCTAssertTrue(shifted.contains("Hello world"))
        XCTAssertTrue(shifted.contains("Second line"))
        XCTAssertTrue(shifted.contains("1\n"))
        XCTAssertTrue(shifted.contains("2\n"))
    }

    func testSubHalfSecondOffset() {
        let srt = "1\n00:01:00,000 --> 00:01:05,000\nTest\n"
        let shifted = SRTShift.shift(srt, by: 0.5)
        XCTAssertTrue(shifted.contains("00:01:00,500 --> 00:01:05,500"))
    }

    func testHoursCarryOver() {
        let srt = "1\n00:59:59,900 --> 01:00:00,100\nTest\n"
        let shifted = SRTShift.shift(srt, by: 0.5)
        XCTAssertTrue(shifted.contains("01:00:00,400 --> 01:00:00,600"))
    }
}

final class SiblingSubtitleFinderTests: XCTestCase {
    private var tmpDir: URL!

    override func setUp() {
        super.setUp()
        tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SiblingSubtitleFinderTests_\(arc4random())")
        try! FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tmpDir)
        super.tearDown()
    }

    @discardableResult
    private func touch(_ name: String) -> URL {
        let url = tmpDir.appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return url
    }

    func testNoSubtitlesReturnsEmpty() {
        let video = touch("Movie.mkv")
        touch("ReadMe.txt")
        XCTAssertTrue(SiblingSubtitleFinder.find(for: video).isEmpty)
    }

    func testExactSrtFound() {
        let video = touch("Movie.mkv")
        let srt = touch("Movie.srt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video), [srt])
    }

    func testLanguageTaggedSrtFound() {
        let video = touch("Movie.mkv")
        let srt = touch("Movie.en.srt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video), [srt])
    }

    func testExactMatchRanksAboveLanguageTagged() {
        let video = touch("Movie.mkv")
        let exact = touch("Movie.srt")
        touch("Movie.en.srt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video).first, exact)
    }

    func testEnglishTagRanksAboveOtherLanguages() {
        let video = touch("Film.mkv")
        let en = touch("Film.en.srt")
        touch("Film.fr.srt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video).first, en)
    }

    func testSrtRanksAboveVtt() {
        let video = touch("Show.mkv")
        let srt = touch("Show.srt")
        touch("Show.vtt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video).first, srt)
    }

    func testDoesNotMatchUnrelatedFiles() {
        let video = touch("Movie.mkv")
        touch("OtherMovie.srt")
        XCTAssertTrue(SiblingSubtitleFinder.find(for: video).isEmpty)
    }

    func testNonexistentDirectoryReturnsEmpty() {
        let video = URL(fileURLWithPath: "/no/such/dir/Movie.mkv")
        XCTAssertTrue(SiblingSubtitleFinder.find(for: video).isEmpty)
    }

    func testLocaleTagVariantMatches() {
        let video = touch("Doc.mp4")
        let srt = touch("Doc.en.US.srt")
        XCTAssertEqual(SiblingSubtitleFinder.find(for: video), [srt])
    }
}
