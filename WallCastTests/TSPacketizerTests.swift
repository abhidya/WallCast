//  TSPacketizerTests.swift
//  WallCastTests — unit tests for TSPacketizer (AVCC→Annex B, PAT/PMT, PES, 188-byte alignment)
//  MIT License

import XCTest
@testable import WallCast

final class TSPacketizerTests: XCTestCase {

    // MARK: - Helpers

    private func makeAVCC(_ naluBytes: [UInt8]) -> Data {
        var d = Data()
        let n = UInt32(naluBytes.count)
        d.append(UInt8((n >> 24) & 0xFF))
        d.append(UInt8((n >> 16) & 0xFF))
        d.append(UInt8((n >> 8) & 0xFF))
        d.append(UInt8(n & 0xFF))
        d.append(contentsOf: naluBytes)
        return d
    }

    private func pid(_ pkt: [UInt8]) -> UInt16 {
        (UInt16(pkt[1] & 0x1F) << 8) | UInt16(pkt[2])
    }

    private func pusi(_ pkt: [UInt8]) -> Bool { pkt[1] & 0x40 != 0 }

    private func splitPackets(_ data: Data) -> [[UInt8]] {
        stride(from: data.startIndex, to: data.endIndex, by: 188)
            .map { Array(data[$0 ..< min($0 + 188, data.endIndex)]) }
    }

    private func countStartCodes(in data: Data) -> Int {
        let bytes = Array(data)
        let sc: [UInt8] = [0, 0, 0, 1]
        var count = 0
        for i in 0 ..< bytes.count - 3 where Array(bytes[i ..< i + 4]) == sc {
            count += 1
        }
        return count
    }

    // MARK: - 188-byte alignment

    func testOutputIsMultipleOf188_deltaFrame() {
        let nalu: [UInt8] = [0x41] + [UInt8](repeating: 0xAB, count: 100)
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 90_000, isKeyframe: false)
        XCTAssertGreaterThan(out.count, 0)
        XCTAssertEqual(out.count % 188, 0)
    }

    func testOutputIsMultipleOf188_keyframe() {
        let nalu: [UInt8] = [0x65] + [UInt8](repeating: 0x00, count: 4096)
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: true)
        XCTAssertEqual(out.count % 188, 0)
    }

    // MARK: - Sync bytes

    func testAllPacketsHaveSyncByte() {
        let nalu: [UInt8] = [0x41] + [UInt8](repeating: 0x11, count: 300)
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: false)
        for pkt in splitPackets(out) {
            XCTAssertEqual(pkt[0], 0x47, "TS sync byte missing; got 0x\(String(pkt[0], radix: 16))")
        }
    }

    // MARK: - PAT / PMT on keyframe

    func testKeyframeStartsWithPATthenPMT() {
        let nalu: [UInt8] = [0x65, 0x88]
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: true)
        let pkts = splitPackets(out)
        XCTAssertGreaterThanOrEqual(pkts.count, 3, "Keyframe output needs at least PAT + PMT + PES")
        XCTAssertEqual(pid(pkts[0]), 0x0000, "First packet must be PAT")
        XCTAssertEqual(pid(pkts[1]), 0x1000, "Second packet must be PMT")
    }

    func testDeltaFrameHasNoTablePackets() {
        let nalu: [UInt8] = [0x41, 0x9A, 0x44]
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 90_000, isKeyframe: false)
        let pkts = splitPackets(out)
        XCTAssertFalse(pkts.isEmpty)
        XCTAssertNotEqual(pid(pkts[0]), 0x0000, "Delta frame must not begin with PAT")
        XCTAssertNotEqual(pid(pkts[0]), 0x1000, "Delta frame must not begin with PMT")
    }

    // MARK: - AVCC → Annex B

    func testSingleNALUHasStartCode() {
        let nalu: [UInt8] = [0x65, 0xB8, 0x04, 0x00, 0xFF]
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: true)
        XCTAssertGreaterThanOrEqual(countStartCodes(in: out), 1, "Annex B 00 00 00 01 not found")
    }

    func testThreeNALUsProduceThreeStartCodes() {
        var avcc = Data()
        for byte: UInt8 in [0x67, 0x68, 0x65] {
            avcc.append(0); avcc.append(0); avcc.append(0); avcc.append(3)
            avcc.append(contentsOf: [byte, 0x01, 0x02])
        }
        let out = TSPacketizer.packets(avccData: avcc, pts: 0, isKeyframe: true)
        XCTAssertGreaterThanOrEqual(countStartCodes(in: out), 3)
    }

    // MARK: - PES

    func testFirstVideoPESPacketHasPUSISet() {
        let nalu: [UInt8] = [0x41] + [UInt8](repeating: 0x00, count: 10)
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: false)
        let pkts = splitPackets(out)
        let firstVideo = pkts.first { pid($0) == 0x0100 }
        XCTAssertNotNil(firstVideo, "No video PID 0x0100 packet found")
        XCTAssertTrue(pusi(firstVideo!), "First PES packet must have PUSI flag set")
    }

    // MARK: - PAT CRC non-zero

    func testPATContainsNonZeroCRC() {
        let nalu: [UInt8] = [0x41, 0x00]
        let out = TSPacketizer.packets(avccData: makeAVCC(nalu), pts: 0, isKeyframe: true)
        let pkts = splitPackets(out)
        guard let pat = pkts.first(where: { pid($0) == 0x0000 }) else {
            XCTFail("No PAT packet in keyframe output"); return
        }
        // tableData layout (fixed): 1 pointer_field + 1 table_id + 2 section_len_bytes
        //   + 5 (ts_id + version + sec/last_sec) + 2 program_number + 2 hardcoded PMT PID
        //   + 2 pmtPIDBytes + 4 CRC = 19 bytes. CRC starts at pat[4+15] = pat[19].
        let crcStart = 19
        guard crcStart + 4 <= pat.count else { XCTFail("PAT CRC out of bounds"); return }
        let crc = pat[crcStart ..< crcStart + 4]
        XCTAssertFalse(crc.allSatisfy { $0 == 0 }, "PAT CRC bytes are all zero")
    }

    // MARK: - Keyframe vs delta continuity

    func testDeltaFrameVideoPacketContinuityIsNonZero() {
        // After a keyframe, delta continuity counter advances
        let kfNalu: [UInt8] = [0x65, 0x01]
        let dNalu: [UInt8] = [0x41, 0x02]
        _ = TSPacketizer.packets(avccData: makeAVCC(kfNalu), pts: 0, isKeyframe: true)
        let out = TSPacketizer.packets(avccData: makeAVCC(dNalu), pts: 3_000, isKeyframe: false)
        let pkts = splitPackets(out)
        let videoPacket = pkts.first { pid($0) == 0x0100 }
        XCTAssertNotNil(videoPacket)
        // Continuity counter is the low 4 bits of byte[3]; after keyframe it should be > 0
        let cc = videoPacket![3] & 0x0F
        XCTAssertGreaterThan(cc, 0, "Continuity counter should advance past 0 after keyframe")
    }
}
