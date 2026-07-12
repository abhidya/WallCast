//  TSPacketizer.swift
//  WallCast — pure-value MPEG-TS muxer for live H.264 screen cast.
//  Converts VideoToolbox AVCC-format H.264 NALUs into 188-byte MPEG-TS
//  packets suitable for chunked HTTP streaming to DLNA renderers.
//  MIT License

import Foundation

// MARK: - Public API

/// Converts one H.264 access unit (AVCC format from VideoToolbox) into a
/// sequence of 188-byte MPEG-TS packets ready for HTTP chunked delivery.
///
/// Packet structure on each keyframe: PAT + PMT + video PES (n packets).
/// Packet structure on delta frames:  video PES (n packets).
///
/// Stream identifiers (fixed):
///   PAT  PID 0x0000
///   PMT  PID 0x1000
///   H264 PID 0x0100  stream_type 0x1B
struct TSPacketizer {

    /// Returns TS packets for one H.264 access unit.
    /// - Parameters:
    ///   - avccData: Raw AVCC-format data from VideoToolbox (4-byte big-endian
    ///               length prefix before each NALU).
    ///   - pts:      Presentation timestamp in 90 kHz units (multiply seconds × 90_000).
    ///   - isKeyframe: Emit PAT + PMT before the PES when true.
    static func packets(avccData: Data, pts: UInt64, isKeyframe: Bool) -> Data {
        var out = Data()

        if isKeyframe {
            out.append(contentsOf: patPacket())
            out.append(contentsOf: pmtPacket())
        }

        let annexB = avccToAnnexB(avccData)
        out.append(contentsOf: pesPackets(payload: annexB, pts: pts, isKeyframe: isKeyframe))
        return out
    }
}

// MARK: - AVCC → Annex B

private func avccToAnnexB(_ avcc: Data) -> Data {
    var out = Data()
    var offset = avcc.startIndex
    let startCode: [UInt8] = [0x00, 0x00, 0x00, 0x01]

    while offset + 4 <= avcc.endIndex {
        let naluLen = Int(avcc[offset]) << 24
                    | Int(avcc[offset + 1]) << 16
                    | Int(avcc[offset + 2]) << 8
                    | Int(avcc[offset + 3])
        offset += 4
        guard naluLen > 0, offset + naluLen <= avcc.endIndex else { break }
        out.append(contentsOf: startCode)
        out.append(avcc[offset ..< offset + naluLen])
        offset += naluLen
    }
    return out
}

// MARK: - PAT

private func patPacket() -> [UInt8] {
    // PAT: program_number=1 → PMT PID 0x1000
    let tableData: [UInt8] = [
        0x00,             // pointer_field
        0x00,             // table_id (PAT)
        0xB0, 0x0D,       // section_syntax_indicator=1, section_length=13
        0x00, 0x01,       // transport_stream_id=1
        0xC1,             // reserved=11, version=0, current=1
        0x00, 0x00,       // section_number=0, last_section_number=0
        0x00, 0x01,       // program_number=1
        0xF0, 0x00,       // reserved=1111, PMT PID high=0
        // PMT PID = 0x1000 → high nibble 0xF0 | 0x10, low 0x00 already in nibble above
    ] + pmtPIDBytes() + crc32Bytes(of: Array([
        0x00, 0x00,
        0xB0, 0x0D,
        0x00, 0x01,
        0xC1,
        0x00, 0x00,
        0x00, 0x01,
    ] + pmtPIDBytes()))

    return tsPacket(pid: 0x0000, payload: tableData, pusiFlag: true,
                    continuityCounter: 0, hasPCR: false, pcr: 0)
}

private func pmtPIDBytes() -> [UInt8] {
    // PMT PID = 0x1000 with top 3 bits reserved 111
    let pid: UInt16 = 0x1000
    return [UInt8(0xE0 | UInt8(pid >> 8)), UInt8(pid & 0xFF)]
}

// MARK: - PMT

private func pmtPacket() -> [UInt8] {
    // PMT: PCR PID = 0x0100, one stream: H.264 (0x1B) on PID 0x0100
    let _: [UInt8] = [
        0x00,             // pointer_field
        0x02,             // table_id (PMT)
        0xB0, 0x12,       // section_syntax_indicator=1, section_length=18
        0x00, 0x01,       // program_number=1
        0xC1,             // reserved, version=0, current=1
        0x00, 0x00,       // section_number, last_section_number
        0xF0, 0x00,       // reserved | PCR PID high (PID=0x0100 → 0xF0, 0x00 needs fix below)
    ]
    // PCR PID = 0x0100 → top: 0xE0 | (0x0100>>8)=0xE1, low: 0x00
    let pcrPID: [UInt8] = [0xE1, 0x00]
    let pipeLen: [UInt8] = [0xF0, 0x00]   // program_info_length = 0
    let stream: [UInt8] = [
        0x1B,             // stream_type H.264
        0xE1, 0x00,       // elementary_PID = 0x0100 with reserved 111
        0xF0, 0x00,       // ES_info_length = 0
    ]

    let sectionBody: [UInt8] = [
        0x02,
        0xB0, 0x12,
        0x00, 0x01,
        0xC1,
        0x00, 0x00,
    ] + pcrPID + pipeLen + stream
    let crc = crc32Bytes(of: sectionBody)

    let tableData: [UInt8] = [0x00] + sectionBody + crc
    return tsPacket(pid: 0x1000, payload: tableData, pusiFlag: true,
                    continuityCounter: 0, hasPCR: false, pcr: 0)
}

// MARK: - PES → TS

private var videoContinuity: UInt8 = 0

private func pesPackets(payload annexB: Data, pts: UInt64, isKeyframe: Bool) -> [UInt8] {
    // Build PES header
    var pes = Data()

    // PTS encoding: 4 bits marker + 33-bit PTS
    let p = pts & 0x1_FFFF_FFFF
    let pts0: UInt8 = 0x21 | UInt8((p >> 29) & 0x0E)   // '0011' marker
    let pts1: UInt8 = UInt8((p >> 22) & 0xFF)
    let pts2: UInt8 = UInt8((p >> 14) & 0xFE) | 0x01
    let pts3: UInt8 = UInt8((p >> 7)  & 0xFF)
    let pts4: UInt8 = UInt8((p << 1)  & 0xFE) | 0x01

    let pesHeader: [UInt8] = [
        0x00, 0x00, 0x01,     // start code prefix
        0xE0,                  // stream_id: video
        0x00, 0x00,            // PES packet length = 0 (unbounded)
        0x80,                  // marker 10, scrambling 00, priority 0, alignment 0, copyright 0, original 0
        0x80,                  // PTS_DTS_flags: PTS only (10), remaining flags 0
        0x05,                  // PES header data length
        pts0, pts1, pts2, pts3, pts4,
    ]
    pes.append(contentsOf: pesHeader)
    pes.append(annexB)

    let maxPayload = 184   // 188 - 4 byte TS header (no adaptation field on non-first packets)
    let firstPayload = 184 - 8   // first packet: 4 header + 8-byte PCR adaptation field
    var out: [UInt8] = []
    var offset = 0

    // First TS packet: PUSI=1, adaptation field with PCR
    let pcr90 = pts  // use PTS as PCR base
    let chunk = min(firstPayload, pes.count - offset)
    let stuffing = firstPayload - chunk
    var pkt = tsHeader(pid: 0x0100, pusi: true, adaptationField: true, counter: videoContinuity)
    videoContinuity = (videoContinuity + 1) & 0x0F

    // Adaptation field: length=7+stuffing, PCR present
    let afLen = UInt8(7 + stuffing)
    pkt += [afLen, 0x10]   // length, flags: PCR_flag=1
    pkt += pcrField(pcr90: pcr90)
    pkt += [UInt8](repeating: 0xFF, count: stuffing)
    pkt += Array(pes[offset ..< offset + chunk])
    out += pkt
    offset += chunk

    // Remaining TS packets: no adaptation field
    while offset < pes.count {
        let chunk2 = min(maxPayload, pes.count - offset)
        let stuffing2 = maxPayload - chunk2
        var pkt2 = tsHeader(pid: 0x0100, pusi: false, adaptationField: stuffing2 > 0, counter: videoContinuity)
        videoContinuity = (videoContinuity + 1) & 0x0F
        if stuffing2 > 0 {
            pkt2 += [UInt8(stuffing2 - 1)]   // adaptation_field_length (flags byte eaten by header)
            if stuffing2 > 1 {
                pkt2 += [0x00]               // adaptation field flags = 0
                pkt2 += [UInt8](repeating: 0xFF, count: stuffing2 - 2)
            }
        }
        pkt2 += Array(pes[offset ..< offset + chunk2])
        assert(pkt2.count == 188, "TS packet size \(pkt2.count)")
        out += pkt2
        offset += chunk2
    }

    assert(out.count % 188 == 0, "TS output not aligned: \(out.count)")
    return out
}

// MARK: - TS packet helpers

private func tsHeader(pid: UInt16, pusi: Bool, adaptationField: Bool, counter: UInt8) -> [UInt8] {
    let byte1: UInt8 = 0x47                              // sync byte
    let byte2: UInt8 = (pusi ? 0x40 : 0x00) | UInt8((pid >> 8) & 0x1F)
    let byte3: UInt8 = UInt8(pid & 0xFF)
    let adaptFlag: UInt8 = adaptationField ? 0x30 : 0x10  // 11=adapt+payload, 01=payload only
    let byte4: UInt8 = adaptFlag | (counter & 0x0F)
    return [byte1, byte2, byte3, byte4]
}

private func tsPacket(pid: UInt16, payload: [UInt8], pusiFlag: Bool,
                      continuityCounter: UInt8, hasPCR: Bool, pcr: UInt64) -> [UInt8] {
    let maxPayload = 184
    let stuffLen = max(0, maxPayload - payload.count)
    var pkt = tsHeader(pid: pid, pusi: pusiFlag, adaptationField: stuffLen > 0 || hasPCR, counter: continuityCounter)
    if stuffLen > 0 || hasPCR {
        let afContentLen = stuffLen - 1 + (hasPCR ? 8 : 0)
        pkt.append(UInt8(max(0, afContentLen)))
        pkt.append(hasPCR ? 0x10 : 0x00)
        if hasPCR { pkt += pcrField(pcr90: pcr) }
        if stuffLen > 1 { pkt += [UInt8](repeating: 0xFF, count: max(0, stuffLen - (hasPCR ? 9 : 2))) }
    }
    pkt += payload.prefix(maxPayload - max(0, stuffLen))
    // Pad to exactly 188 bytes
    if pkt.count < 188 { pkt += [UInt8](repeating: 0xFF, count: 188 - pkt.count) }
    return Array(pkt.prefix(188))
}

private func pcrField(pcr90: UInt64) -> [UInt8] {
    // PCR = pcr90 * 300 (extend to 27 MHz base), extension = 0
    let base = pcr90 & 0x1_FFFF_FFFF
    let b0 = UInt8((base >> 25) & 0xFF)
    let b1 = UInt8((base >> 17) & 0xFF)
    let b2 = UInt8((base >> 9)  & 0xFF)
    let b3 = UInt8((base >> 1)  & 0xFF)
    let b4 = UInt8(((base & 1) << 7) | 0x7E)  // reserved 111111 + ext high
    let b5: UInt8 = 0x00                        // extension low
    return [b0, b1, b2, b3, b4, b5]
}

// MARK: - CRC-32/MPEG

private func crc32Bytes(of data: [UInt8]) -> [UInt8] {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in data {
        crc ^= UInt32(byte) << 24
        for _ in 0..<8 {
            crc = (crc & 0x8000_0000) != 0 ? (crc << 1) ^ 0x04C1_1DB7 : crc << 1
        }
    }
    return [
        UInt8((crc >> 24) & 0xFF),
        UInt8((crc >> 16) & 0xFF),
        UInt8((crc >> 8)  & 0xFF),
        UInt8( crc        & 0xFF),
    ]
}
