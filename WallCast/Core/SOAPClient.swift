//  SOAPClient.swift
//  WallCast — minimal SOAP 1.1 client for UPnP control actions.
//  MIT License

import Foundation

enum SOAPClient {
    /// Invoke a UPnP action and return the response's child element texts keyed by tag name.
    static func invoke(
        action: String,
        serviceType: String,
        controlURL: URL,
        arguments: [(String, String)] = [],
        httpClient: any HTTPClient = URLSessionHTTPClient.shared
    ) async throws -> [String: String] {
        let args = arguments
            .map { "<\($0.0)>\(xmlEscape($0.1))</\($0.0)>" }
            .joined()
        let envelope = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
        <s:Body>
        <u:\(action) xmlns:u="\(serviceType)">\(args)</u:\(action)>
        </s:Body>
        </s:Envelope>
        """

        var request = URLRequest(url: controlURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\(serviceType)#\(action)\"", forHTTPHeaderField: "SOAPACTION")
        request.httpBody = envelope.data(using: .utf8)

        let (data, response) = try await httpClient.data(for: request)
        let http = response as? HTTPURLResponse
        let fields = SOAPResponseParser().parse(data: data)

        if let status = http?.statusCode, status >= 400 {
            let detail = fields["errorDescription"] ?? fields["faultstring"] ?? "HTTP \(status)"
            throw WallCastError.soapFault(detail)
        }
        return fields
    }

    static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

/// Flattens a SOAP response into { elementName: text } (last value wins).
private final class SOAPResponseParser: NSObject, XMLParserDelegate {
    private var fields: [String: String] = [:]
    private var text = ""

    func parse(data: Data) -> [String: String] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return fields
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let local = name.contains(":") ? String(name.split(separator: ":").last!) : name
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { fields[local] = value }
    }
}
