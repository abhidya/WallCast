//  AVTransportClient.swift
//  WallCast — AVTransport + RenderingControl control point for a renderer.
//  MIT License

import Foundation

/// The renderer-control seam CastingSession depends on, so its lifecycle can be
/// tested without a live device (the production adapter is AVTransportClient).
protocol AVTransportControlling {
    func setMedia(_ resource: MediaResourceDescriptor) async throws
    func play() async throws
    func pause() async throws
    func stop() async throws
    func seek(to seconds: TimeInterval) async throws
    func setVolume(_ volume: Int) async throws
    func setMute(_ muted: Bool) async throws
    func playbackState() async throws -> PlaybackState
}

struct AVTransportClient: AVTransportControlling {
    let device: DLNADevice
    let httpClient: any HTTPClient

    init(device: DLNADevice, httpClient: any HTTPClient = URLSessionHTTPClient.shared) {
        self.device = device
        self.httpClient = httpClient
    }

    private var avTransport: UPnPService? { device.service(matching: "AVTransport") }
    private var renderingControl: UPnPService? { device.service(matching: "RenderingControl") }

    // MARK: - AVTransport

    func setMedia(_ resource: MediaResourceDescriptor) async throws {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        let subtitleAttributes: String
        let subtitleElements: String
        if let subtitle = resource.subtitle {
            let escapedSubtitleURI = SOAPClient.xmlEscape(subtitle.uri)
            let escapedFormat = SOAPClient.xmlEscape(subtitle.format)
            let escapedProtocolInfo = SOAPClient.xmlEscape(subtitle.protocolInfo)
            subtitleAttributes = " pv:subtitleFileType=\"\(escapedFormat.uppercased())\" pv:subtitleFileUri=\"\(escapedSubtitleURI)\""
            subtitleElements = """
            <sec:CaptionInfoEx sec:type="\(escapedFormat)">\(escapedSubtitleURI)</sec:CaptionInfoEx>\
            <res protocolInfo="\(escapedProtocolInfo)">\(escapedSubtitleURI)</res>
            """
        } else {
            subtitleAttributes = ""
            subtitleElements = ""
        }
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" \
        xmlns:dc="http://purl.org/dc/elements/1.1/" \
        xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" \
        xmlns:sec="http://www.sec.co.kr/" \
        xmlns:pv="http://www.pv.com/pvns/">\
        <item id="wallcast-0" parentID="-1" restricted="1">\
        <dc:title>\(SOAPClient.xmlEscape(resource.title))</dc:title>\
        <upnp:class>\(SOAPClient.xmlEscape(resource.upnpClass))</upnp:class>\
        <res protocolInfo="\(SOAPClient.xmlEscape(resource.protocolInfo))"\(subtitleAttributes)>\(SOAPClient.xmlEscape(resource.uri))</res>\
        \(subtitleElements)\
        </item></DIDL-Lite>
        """
        _ = try await SOAPClient.invoke(
            action: "SetAVTransportURI",
            serviceType: svc.serviceType,
            controlURL: svc.controlURL,
            arguments: [
                ("InstanceID", "0"),
                ("CurrentURI", resource.uri),
                ("CurrentURIMetaData", didl),
            ],
            httpClient: httpClient
        )
    }

    func setMedia(uri: String, title: String, upnpClass: String = "object.item.videoItem", protocolInfo: String) async throws {
        let resource = MediaResourceDescriptor(
            uri: uri,
            title: title,
            mimeType: "",
            upnpClass: upnpClass,
            protocolInfo: protocolInfo,
            dlnaContentFeatures: MediaResourceDescriptor.dlnaContentFeatures
        )
        try await setMedia(resource)
    }

    func play() async throws {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        _ = try await SOAPClient.invoke(action: "Play", serviceType: svc.serviceType, controlURL: svc.controlURL,
                                        arguments: [("InstanceID", "0"), ("Speed", "1")],
                                        httpClient: httpClient)
    }

    func pause() async throws {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        _ = try await SOAPClient.invoke(action: "Pause", serviceType: svc.serviceType, controlURL: svc.controlURL,
                                        arguments: [("InstanceID", "0")],
                                        httpClient: httpClient)
    }

    func stop() async throws {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        _ = try await SOAPClient.invoke(action: "Stop", serviceType: svc.serviceType, controlURL: svc.controlURL,
                                        arguments: [("InstanceID", "0")],
                                        httpClient: httpClient)
    }

    func seek(to seconds: TimeInterval) async throws {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        _ = try await SOAPClient.invoke(action: "Seek", serviceType: svc.serviceType, controlURL: svc.controlURL,
                                        arguments: [
                                            ("InstanceID", "0"),
                                            ("Unit", "REL_TIME"),
                                            ("Target", UPnPTime.format(seconds)),
                                        ],
                                        httpClient: httpClient)
    }

    /// Fetch position + transport state in one combined snapshot.
    func playbackState() async throws -> PlaybackState {
        guard let svc = avTransport else { throw WallCastError.noAVTransport }
        var state = PlaybackState()

        let position = try await SOAPClient.invoke(action: "GetPositionInfo", serviceType: svc.serviceType,
                                                   controlURL: svc.controlURL, arguments: [("InstanceID", "0")],
                                                   httpClient: httpClient)
        state.position = UPnPTime.parse(position["RelTime"] ?? "0:00:00")
        state.duration = UPnPTime.parse(position["TrackDuration"] ?? "0:00:00")
        state.trackURI = position["TrackURI"] ?? ""

        let transport = try await SOAPClient.invoke(action: "GetTransportInfo", serviceType: svc.serviceType,
                                                    controlURL: svc.controlURL, arguments: [("InstanceID", "0")],
                                                    httpClient: httpClient)
        state.transportState = transport["CurrentTransportState"] ?? "STOPPED"

        if let rc = renderingControl {
            if let vol = try? await SOAPClient.invoke(action: "GetVolume", serviceType: rc.serviceType,
                                                      controlURL: rc.controlURL,
                                                      arguments: [("InstanceID", "0"), ("Channel", "Master")],
                                                      httpClient: httpClient) {
                state.volume = Int(vol["CurrentVolume"] ?? "50") ?? 50
            }
            if let mute = try? await SOAPClient.invoke(action: "GetMute", serviceType: rc.serviceType,
                                                       controlURL: rc.controlURL,
                                                       arguments: [("InstanceID", "0"), ("Channel", "Master")],
                                                       httpClient: httpClient) {
                state.muted = (mute["CurrentMute"] ?? "0") == "1"
            }
        }
        return state
    }

    // MARK: - RenderingControl

    func setVolume(_ volume: Int) async throws {
        guard let rc = renderingControl else { return }
        _ = try await SOAPClient.invoke(action: "SetVolume", serviceType: rc.serviceType, controlURL: rc.controlURL,
                                        arguments: [
                                            ("InstanceID", "0"),
                                            ("Channel", "Master"),
                                            ("DesiredVolume", String(max(0, min(100, volume)))),
                                        ],
                                        httpClient: httpClient)
    }

    func setMute(_ muted: Bool) async throws {
        guard let rc = renderingControl else { return }
        _ = try await SOAPClient.invoke(action: "SetMute", serviceType: rc.serviceType, controlURL: rc.controlURL,
                                        arguments: [
                                            ("InstanceID", "0"),
                                            ("Channel", "Master"),
                                            ("DesiredMute", muted ? "1" : "0"),
                                        ],
                                        httpClient: httpClient)
    }
}
