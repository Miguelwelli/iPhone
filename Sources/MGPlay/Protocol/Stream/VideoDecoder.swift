//  VideoDecoder.swift
//  MGPlay
//
//  H.264 decoding via VideoToolbox, rendering through an
//  AVSampleBufferDisplayLayer. Handles both AVCC and Annex-B inputs.
//

import Foundation
import AVFoundation
import VideoToolbox
import CoreMedia

final class VideoDecoder {
    private var session: VTDecompressionSession?
    private var formatDesc: CMVideoFormatDescription?
    private var lastSPS: [UInt8]?
    private var lastPPS: [UInt8]?

    /// Frames decoded per second (approximate, updated by the receiver).
    var onFrameDecoded: (() -> Void)?

    // MARK: - Header (extradata) handling

    /// Configure the decoder from the streaminfo video header.
    /// Accepts an avcC box, an Annex-B SPS/PPS blob, or raw parameter sets.
    func configure(header: [UInt8]) {
        var sps: [UInt8]?
        var pps: [UInt8]?

        if header.first == 0x01 {
            // avcC: [0]=1, [1..3]=profile/compat/level, [4]=0xff|lengthSizeMinusOne, [5]=0xe1|numSPS...
            var i = 6
            if i + 2 <= header.count {
                let spsLen = Int(header.u16BE(i)); i += 2
                if i + spsLen <= header.count {
                    sps = Array(header[i..<i + spsLen]); i += spsLen
                }
            }
            if i < header.count {
                i += 1 // num PPS
                if i + 2 <= header.count {
                    let ppsLen = Int(header.u16BE(i)); i += 2
                    if i + ppsLen <= header.count {
                        pps = Array(header[i..<i + ppsLen])
                    }
                }
            }
        } else {
            // Annex-B: split NAL units
            let nalus = splitAnnexB(header)
            for nalu in nalus {
                guard let first = nalu.first else { continue }
                switch first & 0x1f {
                case 7: sps = nalu
                case 8: pps = nalu
                default: break
                }
            }
        }

        if let sps = sps, let pps = pps {
            setParameterSets(sps: sps, pps: pps)
        }
    }

    private func setParameterSets(sps: [UInt8], pps: [UInt8]) {
        guard sps != lastSPS || pps != lastPPS else { return }
        lastSPS = sps
        lastPPS = pps

        var desc: CMVideoFormatDescription?
        let status = sps.withUnsafeBufferPointer { spsBuf in
            pps.withUnsafeBufferPointer { ppsBuf in
                let pointers: [UnsafePointer<UInt8>] = [spsBuf.baseAddress!, ppsBuf.baseAddress!]
                let sizes: [Int] = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: pointers,
                    parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &desc)
            }
        }
        guard status == noErr, let desc = desc else { return }
        formatDesc = desc
        rebuildSession(format: desc)
    }

    private func rebuildSession(format: CMVideoFormatDescription) {
        if let old = session {
            VTDecompressionSessionInvalidate(old)
            session = nil
        }
        var callback = VTDecompressionOutputCallbackRecord()
        callback.decompressionOutputCallback = { _, _, status, _, imageBuffer, _, _ in
            // Frames are delivered synchronously via VTDecompressionSessionDecodeFrame's
            // output handler in our usage; this callback is unused.
            _ = status
            _ = imageBuffer
        }
        callback.decompressionOutputRefCon = nil
        let attrs: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ]
        var newSession: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            formatDescription: format,
            decoderSpecification: nil,
            imageBufferAttributes: attrs as CFDictionary,
            outputCallback: &callback,
            decompressionSessionOut: &newSession)
        if status == noErr {
            session = newSession
        }
    }

    // MARK: - Frame submission

    /// Feed one assembled H.264 access unit. `nalus` are length-prefixed or
    /// Annex-B; this method normalizes to AVCC length-prefixed.
    /// `emit` receives decoded CVPixelBuffers (on an internal queue).
    func submit(frame data: [UInt8], emit: @escaping (CVPixelBuffer) -> Void) {
        guard let formatDesc = formatDesc, let session = session else { return }

        // If the frame carries its own parameter sets (IDR with inline SPS/PPS), pick them up.
        let nalus = splitNALUs(data)
        for nalu in nalus {
            guard let first = nalu.first else { continue }
            let type = first & 0x1f
            if type == 7 {
                lastSPS = nalu
            } else if type == 8 {
                lastPPS = nalu
            }
        }
        if let sps = lastSPS, let pps = lastPPS {
            if formatDesc == nil || self.formatDesc == nil {
                setParameterSets(sps: sps, pps: pps)
            }
        }

        // Rebuild AVCC sample: 4-byte length prefix per non-parameter-set NALU
        var sample = [UInt8]()
        for nalu in nalus {
            guard let first = nalu.first else { continue }
            let type = first & 0x1f
            if type == 7 || type == 8 { continue } // parameter sets live in the format desc
            sample.appendU32BE(UInt32(nalu.count))
            sample.append(contentsOf: nalu)
        }
        guard !sample.isEmpty else { return }

        var blockBuffer: CMBlockBuffer?
        // Let CMBlockBuffer allocate its own memory (safe across async decode)
        let bbStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: sample.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: sample.count,
            flags: 0,
            blockBufferOut: &blockBuffer)
        guard bbStatus == kCMBlockBufferNoErr, let block = blockBuffer else { return }
        let copyStatus = sample.withUnsafeBufferPointer { buf in
            CMBlockBufferReplaceDataBytes(with: buf.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: sample.count)
        }
        guard copyStatus == kCMBlockBufferNoErr else { return }

        var sampleBuffer: CMSampleBuffer?
        var sampleSize = sample.count
        let sbStatus = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: formatDesc,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSize,
            sampleBufferOut: &sampleBuffer)
        guard sbStatus == noErr, let sb = sampleBuffer else { return }

        var flagsOut = VTDecodeInfoFlags()
        let decodeStatus = VTDecompressionSessionDecodeFrameWithOutputHandler(
            session,
            sampleBuffer: sb,
            flags: [],
            infoFlagsOut: &flagsOut) { status, _, imageBuffer, _, _ in
                guard status == noErr, let image = imageBuffer else { return }
                emit(image)
            }
        _ = decodeStatus
        onFrameDecoded?()
    }

    // MARK: - NAL unit splitting

    /// Split Annex-B (start-code delimited) data into NAL units.
    private func splitAnnexB(_ data: [UInt8]) -> [[UInt8]] {
        var nalus: [[UInt8]] = []
        var i = 0
        var start = -1
        while i + 3 <= data.count {
            let isStart3 = data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1
            let isStart4 = i + 4 <= data.count && data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 0 && data[i + 3] == 1
            if isStart3 || isStart4 {
                if start >= 0 {
                    nalus.append(Array(data[start..<i]))
                }
                let skip = isStart4 ? 4 : 3
                i += skip
                start = i
            } else {
                i += 1
            }
        }
        if start >= 0 && start < data.count {
            nalus.append(Array(data[start...]))
        }
        return nalus
    }

    /// Split into NAL units, auto-detecting Annex-B vs length-prefixed.
    private func splitNALUs(_ data: [UInt8]) -> [[UInt8]] {
        if data.count >= 4 {
            let startsWithStartCode = data[0] == 0 && data[1] == 0 && (data[2] == 1 || (data[2] == 0 && data[3] == 1))
            if startsWithStartCode {
                return splitAnnexB(data)
            }
            // Assume 4-byte length prefixes
            var nalus: [[UInt8]] = []
            var i = 0
            while i + 4 <= data.count {
                let len = Int(data.u32BE(i))
                i += 4
                guard len > 0, i + len <= data.count else { break }
                nalus.append(Array(data[i..<i + len]))
                i += len
            }
            return nalus.isEmpty ? [data] : nalus
        }
        return [data]
    }

    func invalidate() {
        if let old = session {
            VTDecompressionSessionInvalidate(old)
        }
        session = nil
    }
}
