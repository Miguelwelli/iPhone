//  AudioPlayer.swift
//  MGPlay
//
//  AAC-LC playback: AudioToolbox decoding + AVAudioEngine output.
//

import Foundation
import AVFoundation
import AudioToolbox

final class AudioPlayer {
    struct Header {
        var channels: UInt8
        var bits: UInt8
        var rate: UInt32
        var frameSize: UInt32

        static func parse(_ data: [UInt8]) -> Header? {
            guard data.count >= 0xe else { return nil }
            return Header(channels: data[0], bits: data[1],
                          rate: data.u32BE(2), frameSize: data.u32BE(6))
        }
    }

    private let queue = DispatchQueue(label: "mgplay.audio")
    private var converter: AudioConverterRef?
    private var inputASBD = AudioStreamBasicDescription()
    private var outputFormat: AVAudioFormat?
    private var frameSize: Int = 1024
    private var channels: Int = 2

    private let engine = AVAudioEngine()
    private var playerNode: AVAudioPlayerNode?
    private var started = false
    var volume: Float = 1.0 {
        didSet { queue.async { self.engine.mainMixerNode.outputVolume = self.volume } }
    }

    func configure(header: Header) {
        queue.async { [weak self] in
            self?.configureLocked(header: header)
        }
    }

    private func configureLocked(header: Header) {
        teardown()
        channels = Int(max(1, header.channels))
        frameSize = Int(max(128, header.frameSize))

        // Input: raw AAC-LC packets. PS4 sends 480-sample frames per header but
        // AAC-LC decodes to 1024 samples; claim 1024 and let the converter report
        // the real frame count on output.
        var inASBD = AudioStreamBasicDescription(
            mSampleRate: Float64(max(8000, header.rate)),
            mFormatID: kAudioFormatMPEG4AAC,
            mFormatFlags: 0,
            mBytesPerPacket: 0,
            mFramesPerPacket: 1024,
            mBytesPerFrame: 0,
            mChannelsPerFrame: UInt32(channels),
            mBitsPerChannel: 0,
            mReserved: 0)

        // Output: 32-bit float, non-interleaved, same rate
        let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                      sampleRate: inASBD.mSampleRate,
                                      channels: AVAudioChannelCount(channels),
                                      interleaved: false)
        guard let out = outFormat else { return }
        outputFormat = out
        var outASBD = out.streamDescription.pointee

        var conv: AudioConverterRef?
        let status = AudioConverterNew(&inASBD, &outASBD, &conv)
        guard status == noErr, let converter = conv else { return }
        self.converter = converter
        inputASBD = inASBD

        do {
            try engine.attach(makePlayer())
            engine.connect(playerNode!, to: engine.mainMixerNode, format: out)
            engine.mainMixerNode.outputVolume = volume
            try engine.start()
            playerNode?.play()
            started = true
        } catch {
            started = false
        }
    }

    private func makePlayer() -> AVAudioPlayerNode {
        if let existing = playerNode { return existing }
        let node = AVAudioPlayerNode()
        playerNode = node
        return node
    }

    func enqueueAAC(_ frame: [UInt8]) {
        guard started else { return }
        queue.async { [weak self] in
            self?.decodeAndPlay(frame)
        }
    }

    private func decodeAndPlay(_ packet: [UInt8]) {
        guard let converter = converter, let outFormat = outputFormat, let player = playerNode else { return }

        let inputBlock: AudioConverterComplexInputDataProc = { _, packetCount, audioBufferList, packetDescriptions, userData in
            guard let userData = userData else { packetCount.pointee = 0; return noErr }
            let ctx = userData.assumingMemoryBound(to: InputContext.self)
            if ctx.pointee.consumed { packetCount.pointee = 0; return noErr }
            ctx.pointee.consumed = true
            packetCount.pointee = 1

            let list = UnsafeMutableAudioBufferListPointer(audioBufferList)
            list[0].mNumberChannels = UInt32(ctx.pointee.channels)
            list[0].mData = UnsafeMutableRawPointer(mutating: ctx.pointee.data.baseAddress)
            list[0].mDataByteSize = UInt32(ctx.pointee.data.count)

            if let pd = packetDescriptions {
                pd.pointee?.pointee.mStartOffset = 0
                pd.pointee?.pointee.mVariableFramesInPacket = 0
                pd.pointee?.pointee.mDataByteSize = UInt32(ctx.pointee.data.count)
            }
            return noErr
        }

        var data = packet
        data.withUnsafeMutableBufferPointer { dataBuf in
            var ctx = InputContext(data: dataBuf, channels: channels, consumed: false)
            withUnsafeMutablePointer(to: &ctx) { ctxPtr in
                guard let bufferList = outFormat.bufferList(capacity: 2048)?.mutableAudioBufferList else { return }
                var packetDesc = AudioStreamPacketDescription()
                var frames = UInt32(2048)
                let status = AudioConverterFillComplexBuffer(converter, inputBlock, ctxPtr, &frames, bufferList, &packetDesc)
                guard (status == noErr || status == 1), frames > 0 else { return }

                if let pcmBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: frames) {
                    pcmBuffer.frameLength = frames
                    let outList = UnsafeMutableAudioBufferListPointer(pcmBuffer.mutableAudioBufferList)
                    let inList = UnsafeMutableAudioBufferListPointer(bufferList)
                    for i in 0..<min(outList.count, inList.count) {
                        if let src = inList[i].mData, let dst = outList[i].mData {
                            memcpy(dst, src, Int(inList[i].mDataByteSize))
                        }
                    }
                    player.scheduleBuffer(pcmBuffer)
                }
            }
        }
    }

    private struct InputContext {
        var data: UnsafeMutableBufferPointer<UInt8>
        var channels: Int
        var consumed: Bool
    }

    func stop() {
        queue.async { [weak self] in
            self?.teardown()
        }
    }

    private func teardown() {
        playerNode?.stop()
        engine.stop()
        if let conv = converter {
            AudioConverterDispose(conv)
        }
        converter = nil
        started = false
    }
}

extension AVAudioFormat {
    /// Build an AudioBufferList-backed scratch buffer matching this format.
    func bufferList(capacity frames: Int) -> AVAudioPCMBuffer? {
        AVAudioPCMBuffer(pcmFormat: self, frameCapacity: AVAudioFrameCount(frames))
    }
}
