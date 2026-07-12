//  E2ETests.swift
//  WallCastTests — end-to-end flows over real localhost HTTP:
//  control point ↔ mock renderer, server browsing, and local file serving.
//  MIT License

import XCTest
@testable import WallCast

final class AVTransportE2ETests: XCTestCase {
    private func makeRenderer(_ mock: MockUPnPDevice) -> DLNADevice {
        DLNADevice(
            id: "uuid:mock-renderer",
            friendlyName: "Mock TV",
            manufacturer: "WallCastTests",
            modelName: "MK-1",
            deviceType: "urn:schemas-upnp-org:device:MediaRenderer:1",
            location: mock.url(path: "/desc.xml"),
            services: [
                UPnPService(serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                            controlURL: mock.url(path: "/avt")),
                UPnPService(serviceType: "urn:schemas-upnp-org:service:RenderingControl:1",
                            controlURL: mock.url(path: "/rc")),
            ]
        )
    }

    /// Full cast flow: SetAVTransportURI → Play → Pause → Seek → Stop.
    func testCastFlowSendsCorrectSOAPActions() async throws {
        let mock = try MockUPnPDevice(routes: [:])
        defer { mock.stop() }
        mock.handler = { request in
            guard let action = request.headers["soapaction"] else { return nil }
            // SOAPACTION: "urn:...:service:AVTransport:1#Play" → Play
            let name = action.split(separator: "#").last.map { $0.replacingOccurrences(of: "\"", with: "") } ?? ""
            return (200, "text/xml", SOAPFixtures.emptyResponse(action: name))
        }

        let client = AVTransportClient(device: makeRenderer(mock))
        try await client.setMedia(
            uri: "http://192.168.1.5:9999/token/file.mp4",
            title: "Cats & Dogs <test>",
            protocolInfo: "http-get:*:video/mp4:DLNA.ORG_OP=01"
        )
        try await client.play()
        try await client.pause()
        try await client.seek(to: 90)
        try await client.stop()

        let actions = mock.requests.compactMap { $0.headers["soapaction"] }
        XCTAssertEqual(actions.count, 5)
        XCTAssertTrue(actions[0].contains("#SetAVTransportURI"))
        XCTAssertTrue(actions[1].contains("#Play"))
        XCTAssertTrue(actions[2].contains("#Pause"))
        XCTAssertTrue(actions[3].contains("#Seek"))
        XCTAssertTrue(actions[4].contains("#Stop"))

        // SetAVTransportURI body: URI present, DIDL metadata escaped, title XML-escaped.
        let setBody = mock.requests[0].body
        XCTAssertTrue(setBody.contains("http://192.168.1.5:9999/token/file.mp4"))
        XCTAssertTrue(setBody.contains("&lt;DIDL-Lite"), "DIDL metadata must be XML-escaped inside the envelope")
        XCTAssertTrue(setBody.contains("Cats &amp;amp; Dogs"), "title must be double-escaped via DIDL then envelope")

        // Seek body uses REL_TIME with UPnP duration format.
        XCTAssertTrue(mock.requests[3].body.contains("<Target>0:01:30</Target>"))

        // Every request must carry a SOAP content type.
        for request in mock.requests {
            XCTAssertEqual(request.method, "POST")
            XCTAssertTrue(request.headers["content-type"]?.contains("text/xml") ?? false)
        }
    }

    func testPlaybackStateAggregation() async throws {
        let mock = try MockUPnPDevice(routes: [:])
        defer { mock.stop() }
        mock.handler = { request in
            guard let action = request.headers["soapaction"] else { return nil }
            if action.contains("#GetPositionInfo") {
                return (200, "text/xml", SOAPFixtures.response(action: "GetPositionInfo", fields: [
                    ("Track", "1"),
                    ("TrackDuration", "0:21:30"),
                    ("RelTime", "0:01:05"),
                    ("TrackURI", "http://example/x.mp4"),
                ]))
            }
            if action.contains("#GetTransportInfo") {
                return (200, "text/xml", SOAPFixtures.response(action: "GetTransportInfo", fields: [
                    ("CurrentTransportState", "PLAYING"),
                    ("CurrentTransportStatus", "OK"),
                    ("CurrentSpeed", "1"),
                ]))
            }
            if action.contains("#GetVolume") {
                return (200, "text/xml", SOAPFixtures.response(
                    action: "GetVolume",
                    service: "urn:schemas-upnp-org:service:RenderingControl:1",
                    fields: [("CurrentVolume", "37")]
                ))
            }
            if action.contains("#GetMute") {
                return (200, "text/xml", SOAPFixtures.response(
                    action: "GetMute",
                    service: "urn:schemas-upnp-org:service:RenderingControl:1",
                    fields: [("CurrentMute", "1")]
                ))
            }
            return (500, "text/xml", "unexpected action")
        }

        let state = try await AVTransportClient(device: makeRenderer(mock)).playbackState()
        XCTAssertEqual(state.transportState, "PLAYING")
        XCTAssertTrue(state.isPlaying)
        XCTAssertEqual(state.position, 65)
        XCTAssertEqual(state.duration, 1290)
        XCTAssertEqual(state.volume, 37)
        XCTAssertTrue(state.muted)
    }

    func testSetMediaIncludesExternalSubtitleHints() async throws {
        let mock = try MockUPnPDevice(routes: [:])
        defer { mock.stop() }
        mock.handler = { request in
            guard let action = request.headers["soapaction"] else { return nil }
            let name = action.split(separator: "#").last.map { $0.replacingOccurrences(of: "\"", with: "") } ?? ""
            return (200, "text/xml", SOAPFixtures.emptyResponse(action: name))
        }

        var resource = MediaResourceDescriptor(
            uri: "http://192.168.1.5:9999/token/file.mp4",
            title: "Movie",
            mimeType: "video/mp4",
            upnpClass: "object.item.videoItem",
            protocolInfo: "http-get:*:video/mp4:DLNA.ORG_OP=01",
            dlnaContentFeatures: "DLNA.ORG_OP=01"
        )
        resource.subtitle = MediaResourceDescriptor.Subtitle(
            localFile: URL(fileURLWithPath: "/tmp/Movie.en.srt"),
            servedURL: URL(string: "http://192.168.1.5:9999/token/file.srt")!
        )

        try await AVTransportClient(device: makeRenderer(mock)).setMedia(resource)

        let body = mock.requests[0].body
        XCTAssertTrue(body.contains("sec:CaptionInfoEx"))
        XCTAssertTrue(body.contains("pv:subtitleFileUri"))
        XCTAssertTrue(body.contains("http://192.168.1.5:9999/token/file.srt"))
        XCTAssertTrue(body.contains("http-get:*:text/srt:*"))
    }

    func testDeviceWithoutAVTransportThrows() async {
        let device = DLNADevice(
            id: "uuid:dumb", friendlyName: "Dumb", manufacturer: "", modelName: "",
            deviceType: "urn:other:device:Thing:1",
            location: URL(string: "http://127.0.0.1:1/d.xml")!, services: []
        )
        do {
            try await AVTransportClient(device: device).play()
            XCTFail("expected noAVTransport")
        } catch {
            XCTAssertTrue(error is WallCastError)
        }
    }
}

final class ContentDirectoryE2ETests: XCTestCase {
    func testBrowseParsesEscapedDIDLResult() async throws {
        // ContentDirectory returns DIDL XML-escaped inside <Result> — the real-world tricky bit.
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">\
        <container id="1" parentID="0" restricted="1"><dc:title>Videos</dc:title>\
        <upnp:class>object.container</upnp:class></container>\
        <item id="2" parentID="1" restricted="1"><dc:title>Clip</dc:title>\
        <upnp:class>object.item.videoItem</upnp:class>\
        <res protocolInfo="http-get:*:video/mp4:*">http://127.0.0.1:9/m/2.mp4</res></item>\
        </DIDL-Lite>
        """
        let escaped = didl
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let browseResponse = """
        <?xml version="1.0"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
        <s:Body><u:BrowseResponse xmlns:u="urn:schemas-upnp-org:service:ContentDirectory:1">
        <Result>\(escaped)</Result>
        <NumberReturned>2</NumberReturned><TotalMatches>2</TotalMatches><UpdateID>1</UpdateID>
        </u:BrowseResponse></s:Body></s:Envelope>
        """

        let mock = try MockUPnPDevice(routes: ["/cd": (200, "text/xml", browseResponse)])
        defer { mock.stop() }

        let server = DLNADevice(
            id: "uuid:mock-server", friendlyName: "Mock NAS", manufacturer: "", modelName: "",
            deviceType: "urn:schemas-upnp-org:device:MediaServer:1",
            location: mock.url(path: "/desc.xml"),
            services: [UPnPService(serviceType: "urn:schemas-upnp-org:service:ContentDirectory:1",
                                   controlURL: mock.url(path: "/cd"))]
        )

        let items = try await ContentDirectoryClient(device: server).browse(objectID: "0")
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items[0].isContainer)
        XCTAssertEqual(items[0].title, "Videos")
        XCTAssertEqual(items[1].title, "Clip")
        XCTAssertEqual(items[1].resourceURL?.absoluteString, "http://127.0.0.1:9/m/2.mp4")

        // The Browse request itself must ask for direct children of "0".
        let body = mock.requests.first?.body ?? ""
        XCTAssertTrue(body.contains("<ObjectID>0</ObjectID>"))
        XCTAssertTrue(body.contains("<BrowseFlag>BrowseDirectChildren</BrowseFlag>"))
    }
}

final class ManualAddE2ETests: XCTestCase {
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

    @MainActor
    func testControllerManualAddUsesRealProbeAgainstLocalDescriptionURL() async throws {
        let mock = try MockUPnPDevice(routes: [
            "/description.xml": (200, "text/xml", DeviceDescriptionLoaderTests.rendererXML),
        ])
        defer { mock.stop() }
        let store = MemoryStore()
        let persistence = WallCastPersistence(key: "manual-add-e2e", store: store)
        let controller = CastController(
            persistence: persistence,
            deviceProbe: DeviceProbe()
        )

        await controller.addManually(address: mock.url(path: "/description.xml").absoluteString)

        let device = try XCTUnwrap(controller.devices.first)
        XCTAssertEqual(controller.devices.count, 1)
        XCTAssertTrue(device.manuallyAdded)
        XCTAssertEqual(device.kind, .renderer)
        XCTAssertEqual(device.friendlyName, "[TV] Living Room")
        XCTAssertEqual(persistence.load().manualDevices, [device])
        XCTAssertEqual(controller.diagnostics.events.last?.title, "Manual add succeeded")
        XCTAssertNil(controller.lastError)
    }
}

final class LocalFileServerE2ETests: XCTestCase {
    private var server: LocalFileServer!
    private var fileURL: URL!
    private let payload = Data((0..<100_000).map { UInt8($0 % 251) })

    override func setUpWithError() throws {
        server = LocalFileServer()
        try server.start()
        XCTAssertNotEqual(server.port, 0, "file server never became ready")

        fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wallcast-test-\(UUID().uuidString).mp4")
        try payload.write(to: fileURL)
    }

    override func tearDownWithError() throws {
        server.stop()
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// register() builds a LAN URL; for tests we hit localhost on the same port.
    private func localURL(from served: URL) -> URL {
        var comps = URLComponents(url: served, resolvingAgainstBaseURL: false)!
        comps.host = "127.0.0.1"
        return comps.url!
    }

    func testFullGET() async throws {
        let served = try server.register(fileURL: fileURL)
        let (data, response) = try await URLSession.shared.data(from: localURL(from: served))
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 200)
        XCTAssertEqual(data, payload)
        XCTAssertEqual(http.value(forHTTPHeaderField: "Accept-Ranges"), "bytes")
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Type"), "video/mp4")
    }

    func testRangeRequestReturns206WithCorrectSlice() async throws {
        let served = try server.register(fileURL: fileURL)
        var request = URLRequest(url: localURL(from: served))
        request.setValue("bytes=1000-1999", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 206)
        XCTAssertEqual(data, payload.subdata(in: 1000..<2000))
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Range"), "bytes 1000-1999/\(payload.count)")
    }

    func testOpenEndedRange() async throws {
        let served = try server.register(fileURL: fileURL)
        var request = URLRequest(url: localURL(from: served))
        request.setValue("bytes=99000-", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 206)
        XCTAssertEqual(data.count, 1000)
        XCTAssertEqual(data, payload.suffix(1000))
    }

    func testSuffixRange() async throws {
        let served = try server.register(fileURL: fileURL)
        var request = URLRequest(url: localURL(from: served))
        request.setValue("bytes=-500", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 206)
        XCTAssertEqual(data, payload.suffix(500))
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Range"),
                       "bytes \(payload.count - 500)-\(payload.count - 1)/\(payload.count)")
    }

    func testUnsatisfiableRangeReturns416() async throws {
        let served = try server.register(fileURL: fileURL)
        var request = URLRequest(url: localURL(from: served))
        request.setValue("bytes=100000-", forHTTPHeaderField: "Range")
        let (_, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 416)
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Range"), "bytes */\(payload.count)")
    }

    func testUnknownTokenIs404() async throws {
        _ = try server.register(fileURL: fileURL)
        let bogus = URL(string: "http://127.0.0.1:\(server.port)/not-a-token/file.mp4")!
        let (_, response) = try await URLSession.shared.data(from: bogus)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 404)
    }

    func testDLNAHeadersPresent() async throws {
        let served = try server.register(fileURL: fileURL)
        let (_, response) = try await URLSession.shared.data(from: localURL(from: served))
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.value(forHTTPHeaderField: "transferMode.dlna.org"), "Streaming")
        XCTAssertNotNil(http.value(forHTTPHeaderField: "contentFeatures.dlna.org"))
    }
}
