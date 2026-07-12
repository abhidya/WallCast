//  DeviceDescription.swift
//  WallCast — fetch and parse a UPnP device description XML.
//  MIT License

import Foundation

enum DeviceDescriptionLoader {
    /// Fetch `location` (a device description URL) and build a DLNADevice.
    static func load(from location: URL, httpClient: any HTTPClient = URLSessionHTTPClient.shared) async throws -> DLNADevice {
        var request = URLRequest(url: location)
        request.timeoutInterval = 8
        let (data, _) = try await httpClient.data(for: request)
        let parser = DeviceDescriptionParser()
        guard let parsed = parser.parse(data: data) else {
            throw WallCastError.badResponse("could not parse device description")
        }
        guard !parsed.deviceType.isEmpty || !parsed.services.isEmpty else {
            throw WallCastError.badResponse("description did not contain a UPnP device")
        }

        let base = parsed.urlBase.flatMap(URL.init(string:)) ?? location
        let services = parsed.services.compactMap { raw -> UPnPService? in
            guard let control = URL(string: raw.controlURL, relativeTo: base)?.absoluteURL else { return nil }
            return UPnPService(serviceType: raw.serviceType, controlURL: control)
        }

        return DLNADevice(
            id: parsed.udn.isEmpty ? location.absoluteString : parsed.udn,
            friendlyName: parsed.friendlyName.isEmpty ? location.host ?? "Unknown device" : parsed.friendlyName,
            manufacturer: parsed.manufacturer,
            modelName: parsed.modelName,
            deviceType: parsed.deviceType,
            location: location,
            services: services
        )
    }
}

/// Minimal XMLParser-based reader for UPnP device description documents.
/// Collects all services across the root device and embedded sub-devices.
private final class DeviceDescriptionParser: NSObject, XMLParserDelegate {
    struct RawService {
        var serviceType = ""
        var controlURL = ""
    }
    struct Result {
        var friendlyName = ""
        var manufacturer = ""
        var modelName = ""
        var deviceType = ""
        var udn = ""
        var urlBase: String?
        var services: [RawService] = []
    }

    private var result = Result()
    private var text = ""
    private var inService = false
    private var currentService = RawService()
    private var deviceDepth = 0   // first <device> is the root device

    func parse(data: Data) -> Result? {
        let parser = XMLParser(data: data)
        parser.delegate = self
        return parser.parse() ? result : nil
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        switch name {
        case "device": deviceDepth += 1
        case "service": inService = true; currentService = RawService()
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if inService {
            switch name {
            case "serviceType": currentService.serviceType = value
            case "controlURL": currentService.controlURL = value
            case "service":
                inService = false
                if !currentService.serviceType.isEmpty, !currentService.controlURL.isEmpty {
                    result.services.append(currentService)
                }
            default: break
            }
            return
        }
        switch name {
        case "device": deviceDepth -= 1
        case "URLBase": result.urlBase = value
        case "friendlyName" where deviceDepth == 1 && result.friendlyName.isEmpty: result.friendlyName = value
        case "manufacturer" where deviceDepth == 1 && result.manufacturer.isEmpty: result.manufacturer = value
        case "modelName" where deviceDepth == 1 && result.modelName.isEmpty: result.modelName = value
        case "deviceType" where deviceDepth == 1 && result.deviceType.isEmpty: result.deviceType = value
        case "UDN" where deviceDepth == 1 && result.udn.isEmpty: result.udn = value
        default: break
        }
    }
}
