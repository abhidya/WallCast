//  ParserTests.swift
//  WallCastTests — XML parsing against realistic device fixtures.
//  MIT License

import XCTest
@testable import WallCast

final class DIDLParserTests: XCTestCase {
    func testParseContainersAndItems() {
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" \
        xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">
        <container id="64" parentID="0" restricted="1" childCount="3">
          <dc:title>Browse Folders</dc:title>
          <upnp:class>object.container.storageFolder</upnp:class>
        </container>
        <item id="64$0$1" parentID="64$0" restricted="1">
          <dc:title>Big Buck Bunny</dc:title>
          <upnp:class>object.item.videoItem</upnp:class>
          <res protocolInfo="http-get:*:video/mp4:DLNA.ORG_OP=01" size="725106140">http://192.168.1.10:8200/MediaItems/22.mp4</res>
        </item>
        <item id="64$0$2" parentID="64$0" restricted="1">
          <dc:title>No Resource Item</dc:title>
          <upnp:class>object.item.audioItem.musicTrack</upnp:class>
        </item>
        </DIDL-Lite>
        """
        let items = DIDLParser().parse(data: didl.data(using: .utf8)!)
        XCTAssertEqual(items.count, 3)

        XCTAssertTrue(items[0].isContainer)
        XCTAssertEqual(items[0].id, "64")
        XCTAssertEqual(items[0].title, "Browse Folders")

        XCTAssertFalse(items[1].isContainer)
        XCTAssertEqual(items[1].title, "Big Buck Bunny")
        XCTAssertEqual(items[1].resourceURL?.absoluteString, "http://192.168.1.10:8200/MediaItems/22.mp4")
        XCTAssertEqual(items[1].protocolInfo, "http-get:*:video/mp4:DLNA.ORG_OP=01")
        XCTAssertEqual(items[1].systemImage, "film")

        XCTAssertNil(items[2].resourceURL)
        XCTAssertEqual(items[2].systemImage, "music.note")
    }

    func testEmptyDIDL() {
        let didl = #"<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/"/>"#
        XCTAssertTrue(DIDLParser().parse(data: didl.data(using: .utf8)!).isEmpty)
    }

    func testAlbumArtURIParsed() {
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" \
        xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">
        <item id="1" parentID="0" restricted="1">
          <dc:title>Track One</dc:title>
          <upnp:class>object.item.audioItem.musicTrack</upnp:class>
          <upnp:albumArtURI>http://192.168.1.10:8200/AlbumArt/1-9.jpg</upnp:albumArtURI>
          <res protocolInfo="http-get:*:audio/mpeg:*">http://192.168.1.10:8200/MediaItems/1.mp3</res>
        </item>
        </DIDL-Lite>
        """
        let items = DIDLParser().parse(data: didl.data(using: .utf8)!)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].artworkURL?.absoluteString, "http://192.168.1.10:8200/AlbumArt/1-9.jpg")
    }

    func testNoAlbumArtURIYieldsNil() {
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" \
        xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">
        <item id="2" parentID="0" restricted="1">
          <dc:title>No Art</dc:title>
          <upnp:class>object.item.videoItem</upnp:class>
        </item>
        </DIDL-Lite>
        """
        let items = DIDLParser().parse(data: didl.data(using: .utf8)!)
        XCTAssertNil(items[0].artworkURL)
    }
}

final class DeviceDescriptionLoaderTests: XCTestCase {
    /// Realistic Samsung-TV-style description with relative control URLs.
    static let rendererXML = """
    <?xml version="1.0"?>
    <root xmlns="urn:schemas-upnp-org:device-1-0">
      <specVersion><major>1</major><minor>0</minor></specVersion>
      <device>
        <deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
        <friendlyName>[TV] Living Room</friendlyName>
        <manufacturer>Samsung Electronics</manufacturer>
        <modelName>UE43AU7100</modelName>
        <UDN>uuid:0a1b2c3d-1111-2222-3333-444455556666</UDN>
        <serviceList>
          <service>
            <serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>
            <serviceId>urn:upnp-org:serviceId:AVTransport</serviceId>
            <controlURL>/upnp/control/AVTransport1</controlURL>
            <eventSubURL>/upnp/event/AVTransport1</eventSubURL>
            <SCPDURL>/AVTransport1.xml</SCPDURL>
          </service>
          <service>
            <serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType>
            <serviceId>urn:upnp-org:serviceId:RenderingControl</serviceId>
            <controlURL>/upnp/control/RenderingControl1</controlURL>
            <eventSubURL>/upnp/event/RenderingControl1</eventSubURL>
            <SCPDURL>/RenderingControl1.xml</SCPDURL>
          </service>
        </serviceList>
      </device>
    </root>
    """

    func testParseRendererDescription() async throws {
        let mock = try MockUPnPDevice(routes: ["/desc.xml": (200, "text/xml", Self.rendererXML)])
        defer { mock.stop() }

        let device = try await DeviceDescriptionLoader.load(from: mock.url(path: "/desc.xml"))
        XCTAssertEqual(device.friendlyName, "[TV] Living Room")
        XCTAssertEqual(device.manufacturer, "Samsung Electronics")
        XCTAssertEqual(device.kind, .renderer)
        XCTAssertEqual(device.id, "uuid:0a1b2c3d-1111-2222-3333-444455556666")

        // Relative controlURL must be resolved against the description's host.
        let avt = try XCTUnwrap(device.service(matching: "AVTransport"))
        XCTAssertEqual(avt.controlURL.absoluteString,
                       mock.url(path: "/upnp/control/AVTransport1").absoluteString)
    }

    func testGarbageDescriptionThrows() async throws {
        let mock = try MockUPnPDevice(routes: ["/desc.xml": (200, "text/html", "<html>not upnp</html")])
        defer { mock.stop() }
        do {
            _ = try await DeviceDescriptionLoader.load(from: mock.url(path: "/desc.xml"))
            XCTFail("HTML should not be accepted as a UPnP device description")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Unexpected response"))
        }
    }
}

final class SOAPResponseTests: XCTestCase {
    func testInvokeParsesResponseFields() async throws {
        let body = """
        <?xml version="1.0"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
          <s:Body>
            <u:GetPositionInfoResponse xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">
              <Track>1</Track>
              <TrackDuration>0:21:30</TrackDuration>
              <RelTime>0:01:05</RelTime>
              <TrackURI>http://192.168.1.10:8200/MediaItems/22.mp4</TrackURI>
            </u:GetPositionInfoResponse>
          </s:Body>
        </s:Envelope>
        """
        let mock = try MockUPnPDevice(routes: ["/ctl": (200, "text/xml", body)])
        defer { mock.stop() }

        let fields = try await SOAPClient.invoke(
            action: "GetPositionInfo",
            serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
            controlURL: mock.url(path: "/ctl"),
            arguments: [("InstanceID", "0")]
        )
        XCTAssertEqual(fields["TrackDuration"], "0:21:30")
        XCTAssertEqual(fields["RelTime"], "0:01:05")
        XCTAssertEqual(UPnPTime.parse(fields["TrackDuration"]!), 1290)
    }

    func testSOAPFaultThrows() async throws {
        let fault = """
        <?xml version="1.0"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">
          <s:Body><s:Fault>
            <faultcode>s:Client</faultcode>
            <faultstring>UPnPError</faultstring>
            <detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0">
              <errorCode>716</errorCode>
              <errorDescription>Resource not found</errorDescription>
            </UPnPError></detail>
          </s:Fault></s:Body>
        </s:Envelope>
        """
        let mock = try MockUPnPDevice(routes: ["/ctl": (500, "text/xml", fault)])
        defer { mock.stop() }

        do {
            _ = try await SOAPClient.invoke(
                action: "Play",
                serviceType: "urn:schemas-upnp-org:service:AVTransport:1",
                controlURL: mock.url(path: "/ctl"),
                arguments: [("InstanceID", "0"), ("Speed", "1")]
            )
            XCTFail("Expected soapFault to be thrown")
        } catch let WallCastError.soapFault(detail) {
            XCTAssertTrue(detail.contains("Resource not found"))
        }
    }
}
