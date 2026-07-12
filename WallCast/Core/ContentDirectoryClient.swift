//  ContentDirectoryClient.swift
//  WallCast — browse a DLNA media server's ContentDirectory.
//  MIT License

import Foundation

struct ContentDirectoryClient {
    let device: DLNADevice
    var httpClient: any HTTPClient = URLSessionHTTPClient.shared

    /// Browse direct children of `objectID` ("0" is the root).
    /// Pages automatically until `TotalMatches` is satisfied (handles servers with >200 items).
    func browse(objectID: String = "0") async throws -> [MediaItem] {
        guard let svc = device.service(matching: "ContentDirectory") else {
            throw WallCastError.noContentDirectory
        }
        var all: [MediaItem] = []
        var startingIndex = 0
        let pageSize = 200

        while true {
            let response = try await SOAPClient.invoke(
                action: "Browse",
                serviceType: svc.serviceType,
                controlURL: svc.controlURL,
                arguments: [
                    ("ObjectID", objectID),
                    ("BrowseFlag", "BrowseDirectChildren"),
                    ("Filter", "*"),
                    ("StartingIndex", "\(startingIndex)"),
                    ("RequestedCount", "\(pageSize)"),
                    ("SortCriteria", ""),
                ],
                httpClient: httpClient
            )
            guard let didl = response["Result"], let data = didl.data(using: .utf8) else {
                throw WallCastError.badResponse("Browse returned no Result")
            }
            let page = DIDLParser().parse(data: data)
            all.append(contentsOf: page)

            let returned = Int(response["NumberReturned"] ?? "") ?? page.count
            let total = Int(response["TotalMatches"] ?? "") ?? page.count
            startingIndex += returned
            if returned == 0 || startingIndex >= total { break }
        }
        return all
    }
}

/// Parses DIDL-Lite documents returned by ContentDirectory Browse.
final class DIDLParser: NSObject, XMLParserDelegate {
    private var items: [MediaItem] = []
    private var text = ""

    private var currentID = ""
    private var currentParent = ""
    private var currentTitle = ""
    private var currentClass = ""
    private var currentRes: URL?
    private var currentProtocolInfo: String?
    private var currentDuration: TimeInterval = 0
    private var currentArtworkURL: URL?
    private var isContainer = false
    private var inEntry = false

    func parse(data: Data) -> [MediaItem] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        let local = name.contains(":") ? String(name.split(separator: ":").last!) : name
        switch local {
        case "container", "item":
            inEntry = true
            isContainer = (local == "container")
            currentID = attributes["id"] ?? ""
            currentParent = attributes["parentID"] ?? ""
            currentTitle = ""
            currentClass = ""
            currentRes = nil
            currentProtocolInfo = nil
            currentDuration = 0
            currentArtworkURL = nil
        case "res" where inEntry:
            if currentProtocolInfo == nil { currentProtocolInfo = attributes["protocolInfo"] }
            if let dur = attributes["duration"] { currentDuration = UPnPTime.parse(dur) }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let local = name.contains(":") ? String(name.split(separator: ":").last!) : name
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inEntry else { return }
        switch local {
        case "title": if currentTitle.isEmpty { currentTitle = value }
        case "class": if currentClass.isEmpty { currentClass = value }
        case "res": if currentRes == nil { currentRes = URL(string: value) }
        case "albumArtURI": if currentArtworkURL == nil { currentArtworkURL = URL(string: value) }
        case "container", "item":
            inEntry = false
            items.append(MediaItem(
                id: currentID,
                parentID: currentParent,
                title: currentTitle.isEmpty ? "(untitled)" : currentTitle,
                isContainer: isContainer,
                resourceURL: currentRes,
                protocolInfo: currentProtocolInfo,
                upnpClass: currentClass,
                duration: currentDuration,
                artworkURL: currentArtworkURL
            ))
        default:
            break
        }
    }
}
