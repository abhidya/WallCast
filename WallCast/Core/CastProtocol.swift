//  CastProtocol.swift
//  WallCast
//  MIT License
//
//  CASTV2 wire layer for Chromecast (ADR-0007 allows the dependency, but the
//  maintained Swift libs are dead, so we speak the protocol directly on
//  Network.framework like the rest of WallCast). A `CastMessage` is a 6-field
//  protobuf; on the socket each message is prefixed with its 4-byte big-endian
//  length. This file is the pure, fully-testable encode/decode + framing — no
//  sockets. Only the STRING payload type is used (payloads are JSON in
//  `payload_utf8`); protocol_version and payload_type are fixed to 0.

import Foundation

/// One CASTV2 `CastMessage`. Fields map to the protobuf:
/// 1=protocol_version(0) 2=source_id 3=destination_id 4=namespace
/// 5=payload_type(0=STRING) 6=payload_utf8.
struct CastMessage: Equatable {
    var sourceId: String
    var destinationId: String
    var namespace: String
    var payload: String

    /// Protobuf body (no length prefix).
    func serialized() -> Data {
        var out = Data()
        Self.appendVarintField(&out, field: 1, value: 0)            // protocol_version CASTV2_1_0
        Self.appendStringField(&out, field: 2, sourceId)
        Self.appendStringField(&out, field: 3, destinationId)
        Self.appendStringField(&out, field: 4, namespace)
        Self.appendVarintField(&out, field: 5, value: 0)            // payload_type STRING
        Self.appendStringField(&out, field: 6, payload)
        return out
    }

    /// Length-prefixed frame ready for the socket.
    func framed() -> Data {
        let body = serialized()
        var out = Data()
        var len = UInt32(body.count).bigEndian
        withUnsafeBytes(of: &len) { out.append(contentsOf: $0) }
        out.append(body)
        return out
    }

    /// Decode a protobuf body (no length prefix). Returns nil on malformed input.
    static func parse(_ data: Data) -> CastMessage? {
        var source = "", destination = "", namespace = "", payload = ""
        var i = data.startIndex
        while i < data.endIndex {
            guard let (tag, afterTag) = readVarint(data, i) else { return nil }
            let field = Int(tag >> 3)
            let wire = Int(tag & 0x7)
            i = afterTag
            switch wire {
            case 0:   // varint — protocol_version / payload_type, skip value
                guard let (_, next) = readVarint(data, i) else { return nil }
                i = next
            case 2:   // length-delimited string/bytes
                guard let (len, afterLen) = readVarint(data, i) else { return nil }
                let start = afterLen
                guard let end = data.index(start, offsetBy: Int(len), limitedBy: data.endIndex) else { return nil }
                let str = String(decoding: data[start..<end], as: UTF8.self)
                switch field {
                case 2: source = str
                case 3: destination = str
                case 4: namespace = str
                case 6: payload = str
                default: break
                }
                i = end
            default:
                return nil
            }
        }
        return CastMessage(sourceId: source, destinationId: destination, namespace: namespace, payload: payload)
    }

    // MARK: - protobuf primitives

    static func encodeVarint(_ value: UInt64) -> Data {
        var v = value
        var out = Data()
        repeat {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            out.append(byte)
        } while v != 0
        return out
    }

    /// Read a base-128 varint at `index`; returns the value and the index after it.
    static func readVarint(_ data: Data, _ index: Data.Index) -> (UInt64, Data.Index)? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        var i = index
        while i < data.endIndex {
            let byte = data[i]
            result |= UInt64(byte & 0x7F) << shift
            i = data.index(after: i)
            if byte & 0x80 == 0 { return (result, i) }
            shift += 7
            if shift >= 64 { return nil }
        }
        return nil
    }

    private static func appendVarintField(_ out: inout Data, field: Int, value: UInt64) {
        out.append(encodeVarint(UInt64(field) << 3 | 0))
        out.append(encodeVarint(value))
    }

    private static func appendStringField(_ out: inout Data, field: Int, _ string: String) {
        let bytes = Data(string.utf8)
        out.append(encodeVarint(UInt64(field) << 3 | 2))
        out.append(encodeVarint(UInt64(bytes.count)))
        out.append(bytes)
    }
}

/// Pulls complete length-prefixed CastMessage frames out of a growing byte
/// buffer (TCP delivers arbitrary chunks). Append received bytes, then drain
/// every whole frame; partial trailing bytes stay buffered for next time.
struct CastFrameReader {
    private var buffer = Data()

    mutating func append(_ data: Data) {
        buffer.append(data)
    }

    /// Remove and return the next complete message body, or nil if incomplete.
    mutating func next() -> Data? {
        guard buffer.count >= 4 else { return nil }
        let len = buffer.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let total = 4 + Int(len)
        guard buffer.count >= total else { return nil }
        let body = buffer.subdata(in: buffer.startIndex.advanced(by: 4)..<buffer.startIndex.advanced(by: total))
        buffer.removeSubrange(buffer.startIndex..<buffer.startIndex.advanced(by: total))
        return body
    }
}
