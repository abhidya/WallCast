//  ScreenCastSession.swift
//  WallCast — live screen/window capture → H.264 → MPEG-TS packets.
//
//  Capture pipeline:
//    SCStream (ScreenCaptureKit)
//    → CMSampleBuffer (CVPixelBuffer, 30 fps)  [runs on encodeQueue]
//    → VTCompressionSession (H.264 baseline, 2 Mbps, real-time)
//    → AVCC NALUs → TSPacketizer
//    → onPackets(Data)  ← caller feeds LocalFileServer.writeScreenPackets
//
//  Sources:
//    .display(SCDisplay)   mirrors the whole display
//    .window(SCWindow)     casts one window (extend-display equivalent)
//  MIT License

import Foundation
import ScreenCaptureKit
import VideoToolbox
import CoreMedia
import CoreVideo

// MARK: - Supporting types

enum ScreenCastState: Equatable {
    case idle
    case starting
    case capturing
    case failed(String)
}

enum ScreenCastSource {
    case display(SCDisplay)
    case window(SCWindow)
}

enum ScreenCastError: Error, LocalizedError {
    case encoderCreateFailed(OSStatus)
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .encoderCreateFailed(let s):
            return "VideoToolbox encoder failed (OSStatus \(s))."
        case .permissionDenied:
            return "Screen Recording permission is required. Enable it in System Settings → Privacy & Security → Screen Recording."
        }
    }
}

// MARK: - Session

/// @MainActor for start/stop/state; encode callbacks are nonisolated and use vtLock.
@MainActor
final class ScreenCastSession: NSObject {

    private(set) var state: ScreenCastState = .idle {
        didSet { onStateChanged?(state) }
    }

    var onStateChanged: ((ScreenCastState) -> Void)?
    /// Set before start(); called from encodeQueue — nonisolated(unsafe) because it's
    /// written once on the main actor and read-only on the encode queue thereafter.
    nonisolated(unsafe) var onPackets: ((Data) -> Void)?

    private var stream: SCStream?
    private let encodeQueue = DispatchQueue(label: "wallcast.screencast.encode", qos: .userInitiated)

    // VT state — protected by vtLock; nonisolated(unsafe) because they're accessed
    // from C callbacks and SCStreamOutput (both nonisolated). NSLock provides safety.
    private let vtLock = NSLock()
    nonisolated(unsafe) private var _vtSession: VTCompressionSession?
    nonisolated(unsafe) private var _ptsBase: CMTime = .invalid

    // MARK: - Discovery

    static func availableContent() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    // MARK: - Lifecycle

    func start(source: ScreenCastSource) async throws {
        guard state == .idle else { return }
        state = .starting

        let (filter, width, height): (SCContentFilter, Int, Int)
        switch source {
        case .display(let display):
            filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
            width  = Int(display.width)
            height = Int(display.height)
        case .window(let window):
            filter = SCContentFilter(desktopIndependentWindow: window)
            width  = Int(window.frame.width)
            height = Int(window.frame.height)
        }

        let capW = min(width, 1920)
        let capH = min(height, 1080)

        let config = SCStreamConfiguration()
        config.width  = capW
        config.height = capH
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true

        do {
            try setupEncoder(width: capW, height: capH)
        } catch {
            state = .failed("Encoder init failed: \(error.localizedDescription)")
            throw error
        }

        let s = SCStream(filter: filter, configuration: config, delegate: nil)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: encodeQueue)
        try await s.startCapture()
        stream = s
        state = .capturing
    }

    func stop() {
        guard state == .capturing || state == .starting else { return }
        let s = stream; stream = nil
        Task { try? await s?.stopCapture() }
        vtLock.withLock {
            if let vt = _vtSession { VTCompressionSessionInvalidate(vt) }
            _vtSession = nil
            _ptsBase = .invalid
        }
        state = .idle
    }

    // MARK: - Encoder setup (called on main actor, vtSession stored under lock)

    private func setupEncoder(width: Int, height: Int) throws {
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(width), height: Int32(height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil, imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: vtOutputCallback,
            refcon: Unmanaged.passRetained(self).toOpaque(),
            compressionSessionOut: &session
        )
        guard status == noErr, let session else {
            throw ScreenCastError.encoderCreateFailed(status)
        }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime,             value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate,       value: 2_000_000 as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel,         value: kVTProfileLevel_H264_Baseline_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval,  value: 60 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(session)
        vtLock.withLock { _vtSession = session }
    }
}

// MARK: - SCStreamOutput (nonisolated — runs on encodeQueue)

extension ScreenCastSession: SCStreamOutput {
    nonisolated func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of outputType: SCStreamOutputType
    ) {
        guard outputType == .screen,
              let imageBuffer = sampleBuffer.imageBuffer else { return }

        let vt = vtLock.withLock { _vtSession }
        guard let vt else { return }

        let pts = sampleBuffer.presentationTimeStamp
        let dur = sampleBuffer.duration
        VTCompressionSessionEncodeFrame(
            vt, imageBuffer: imageBuffer,
            presentationTimeStamp: pts, duration: dur,
            frameProperties: nil, sourceFrameRefcon: nil, infoFlagsOut: nil
        )
    }
}

// MARK: - VideoToolbox output callback (C, nonisolated)

private func vtOutputCallback(
    outputCallbackRefCon: UnsafeMutableRawPointer?,
    sourceFrameRefCon: UnsafeMutableRawPointer?,
    status: OSStatus,
    infoFlags: VTEncodeInfoFlags,
    sampleBuffer: CMSampleBuffer?
) {
    guard status == noErr, let sampleBuffer,
          let ref = outputCallbackRefCon else { return }
    let session = Unmanaged<ScreenCastSession>.fromOpaque(ref).takeUnretainedValue()
    session.handleEncodedFrame(sampleBuffer)
}

extension ScreenCastSession {
    nonisolated fileprivate func handleEncodedFrame(_ sampleBuffer: CMSampleBuffer) {
        guard let dataBuffer = sampleBuffer.dataBuffer else { return }

        var totalLen = 0
        var ptr: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(
            dataBuffer, atOffset: 0, lengthAtOffsetOut: nil,
            totalLengthOut: &totalLen, dataPointerOut: &ptr
        ) == noErr, let ptr else { return }

        let avcc = Data(bytes: ptr, count: totalLen)

        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
        let isKeyframe: Bool
        if let arr = attachments as? [[CFString: Any]],
           let first = arr.first,
           let notSync = first[kCMSampleAttachmentKey_NotSync] as? Bool {
            isKeyframe = !notSync
        } else {
            isKeyframe = true
        }

        let pts = sampleBuffer.presentationTimeStamp
        let base = vtLock.withLock { () -> CMTime in
            if _ptsBase == .invalid { _ptsBase = pts }
            return _ptsBase
        }
        let rel = CMTimeSubtract(pts, base)
        let pts90k = UInt64(max(0, CMTimeGetSeconds(rel) * 90_000))

        let tsData = TSPacketizer.packets(avccData: avcc, pts: pts90k, isKeyframe: isKeyframe)
        onPackets?(tsData)
    }
}
