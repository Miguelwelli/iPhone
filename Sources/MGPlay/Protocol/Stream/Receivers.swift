//  Receivers.swift
//  MGPlay
//
//  Frame assembly for video and audio Takion AV packets.
//  (FEC units are ignored: incomplete frames are dropped and an IDR is requested.)
//

import Foundation
import CoreMedia

final class VideoReceiver {
    private let decoder = VideoDecoder()
    private struct PartialFrame {
        var units: [Int: [UInt8]] = [:]
        var sourceCount: Int = 0
    }
    private var frames: [UInt16: PartialFrame] = [:]
    private var lastFrameIndex: UInt16?
    private let lock = NSLock()

    /// Called for every assembled video sample buffer (may be on a background thread).
    var onSampleBuffer: ((CMSampleBuffer) -> Void)?
    /// Called when a frame is lost so the session can request an IDR.
    var onFrameLost: (() -> Void)?
    var framesDecoded: Int = 0

    func setVideoHeader(_ header: [UInt8]) {
        decoder.configure(header: header)
    }

    func push(_ packet: TakionAVPacket) {
        guard packet.isVideo else { return }
        lock.lock()
        defer { lock.unlock() }

        let sourceCount: Int
        if packet.unitsInFrameTotal >= packet.unitsInFrameFEC {
            sourceCount = Int(packet.unitsInFrameTotal &- packet.unitsInFrameFEC)
        } else {
            return
        }
        guard sourceCount > 0, Int(packet.unitIndex) < sourceCount else { return }

        // Drop everything older than the current frame when a new one starts
        if let last = lastFrameIndex, packet.frameIndex != last {
            let wrapped = packet.frameIndex &- last
            if wrapped > 64 || wrapped == 0 {
                // huge jump – reset
                frames.removeAll()
            } else {
                frames = frames.filter { (key, _) in
                    let d = packet.frameIndex &- key
                    return d < 128
                }
            }
        }
        lastFrameIndex = packet.frameIndex

        var frame = frames[packet.frameIndex] ?? PartialFrame()
        frame.sourceCount = sourceCount
        frame.units[Int(packet.unitIndex)] = [UInt8](packet.data)
        frames[packet.frameIndex] = frame

        if frame.units.count == sourceCount {
            frames.removeValue(forKey: packet.frameIndex)
            var assembled = [UInt8]()
            for i in 0..<sourceCount {
                if let unit = frame.units[i] {
                    assembled.append(contentsOf: unit)
                } else {
                    onFrameLost?()
                    return
                }
            }
            framesDecoded += 1
            decoder.submit(frame: assembled) { [weak self] sampleBuffer in
                self?.onSampleBuffer?(sampleBuffer)
            }
        }
    }

    /// Drop stale partial frames (called periodically).
    func prune() {
        lock.lock()
        if let last = lastFrameIndex {
            frames = frames.filter { (key, _) in (last &- key) < 64 }
        }
        lock.unlock()
    }

    func stop() {
        decoder.invalidate()
    }
}

final class AudioReceiver {
    private let player = AudioPlayer()
    private let lock = NSLock()
    private var lastFrameIndex: UInt16?

    var volume: Float {
        get { player.volume }
        set { player.volume = newValue }
    }

    func setAudioHeader(_ data: [UInt8]) {
        if let header = AudioPlayer.Header.parse(data) {
            player.configure(header: header)
        }
    }

    func push(_ packet: TakionAVPacket) {
        guard !packet.isVideo, packet.codec == 5 else { return }
        let unitSize = packet.audioUnitSize
        let sourceCount = packet.audioSourceUnitsCount
        guard unitSize > 0, sourceCount > 0 else { return }
        guard packet.data.count == unitSize * Int(packet.unitsInFrameTotal) else { return }

        lock.lock()
        let last = lastFrameIndex
        lastFrameIndex = packet.frameIndex &+ UInt16(sourceCount)
        lock.unlock()

        // Drop overflows
        if let last = last {
            let gap = Int16(bitPattern: packet.frameIndex &- last)
            if gap < -8 { return }
        }

        for i in 0..<sourceCount {
            let start = i * unitSize
            let frame = Array(packet.data[start..<start + unitSize])
            player.enqueueAAC(frame)
        }
    }

    func stop() {
        player.stop()
    }
}
