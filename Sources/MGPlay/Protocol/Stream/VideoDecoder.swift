//  VideoDecoder.swift
//  MGPlay
//
//  Turns assembled H.264 access units into CMSampleBuffers for
//  AVSampleBufferDisplayLayer (which performs the hardware decode).
//  Handles both AVCC and Annex-B inputs.
//

import Foundation
import CoreMedia
import CoreVideo

final class VideoDecoder {
    private var formatDesc: CMVideoFormatDescription?
    private var lastSPS: [UInt8]?
    private var lastPPS: [UInt8]?
    private var ptsCounter: Int64 = 0

    /// Called after a sample buffer was produced (used for the FPS counter).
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
    }

    // MARK: - Frame submission

    /// Feed one assembled H.264 access unit. `nalus` may be length-prefixed or
    /// Annex-B; this method normalizes to AVCC length-prefixed.
    /// `emit` receives display-ready sample buffers (on an internal thread).
    func submit(frame data: [UInt8], emit: @escaping (CMSampleBuffer) -> Void) {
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
        if formatDesc == nil, let sps = lastSPS, let pps = lastPPS {
            setParameterSets(sps: sps, pps: pps)
        }
        guard let formatDesc = formatDesc else { return }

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
        // Let CMBlockBuffer allocate its own memory (safe across threads)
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

        // Synthetic monotonic timestamps at 60 fps scale (displayed immediately).
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 60),
            presentationTimeStamp: CMTime(value: ptsCounter, timescale: 60),
            decodeTimeStamp: .invalid)
        ptsCounter += 1

        var sampleBuffer: CMSampleBuffer?
        let sbStatus = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: formatDesc,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: [sample.count],
            sampleBufferOut: &sampleBuffer)
        guard sbStatus == noErr, let sb = sampleBuffer else { return }

        // Show each frame as soon as it arrives (live stream).
        if let raw = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true) {
            let attachments = raw as NSArray
            if let dict = attachments.firstObject as? NSMutableDictionary {
                dict[kCMSampleAttachmentKey_DisplayImmediately] = kCFBooleanTrue
            }
        }

        emit(sb)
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
        formatDesc = nil
        lastSPS = nil
        lastPPS = nil
    }
}
