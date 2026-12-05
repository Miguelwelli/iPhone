//  Takion.swift
//  MGPlay
//
//  Takion UDP protocol: handshake (INIT/COOKIE), message framing,
//  data ACKs, feedback packets and congestion reports.
//  Wire format follows the chiaki implementation.
//

import Foundation
import Security

enum TakionError: Error {
    case invalidResponse
    case timeout
    case disconnected
}

enum TakionPacketType: UInt8 {
    case control = 0
    case feedbackHistory = 1
    case video = 2
    case audio = 3
    case congestion = 5
    case feedbackState = 6
}

enum TakionChunkType: UInt8 {
    case data = 0
    case initial = 1
    case initAck = 2
    case dataAck = 3
    case cookie = 0xa
    case cookieAck = 0xb
}

/// v9 AV packet parsed from the wire.
struct TakionAVPacket {
    var isVideo: Bool
    var packetIndex: UInt16
    var frameIndex: UInt16
    var unitIndex: UInt16
    var unitsInFrameTotal: UInt16
    var unitsInFrameFEC: UInt16
    var codec: UInt8
    var keyPos: UInt64
    var data: Data

    /// Audio codec-5: unit size (bytes) derived from the FEC field.
    var audioUnitSize: Int { Int(unitsInFrameFEC >> 8) }
    /// Audio codec-5: number of source units in this packet.
    var audioSourceUnitsCount: Int { Int(unitsInFrameFEC & 0xf) }
}

final class Takion {
    private let sock: UDPSocket
    private(set) var tagRemote: UInt32 = 0
    private var seqNumLocal: UInt32 = 0
    private var keyPosLocal: UInt64 = 0
    private var gkcryptLocal: GKCrypt?
    private var gkcryptRemote: GKCrypt?
    let tagLocal: UInt32

    var onAVPacket: ((TakionAVPacket) -> Void)?
    var onControlMessage: ((UInt32, Data) -> Void)?

    private static let aRwnd: UInt32 = 0x19000
    private static let cookieSize = 0x20

    init(sock: UDPSocket) {
        self.sock = sock
        var tag: UInt32 = 0
        _ = SecRandomCopyBytes(kSecRandomDefault, 4, &tag)
        if tag == 0 { tag = 0x4823 }
        self.tagLocal = tag
        self.seqNumLocal = tag
    }

    func setCrypt(local: GKCrypt, remote: GKCrypt) {
        self.gkcryptLocal = local
        self.gkcryptRemote = remote
        self.keyPosLocal = 0
    }

    // MARK: - Handshake

    func connect() throws {
        let cookie = try handshake()
        _ = cookie
    }

    private func handshake() throws -> Data {
        var initAckPayload: (tag: UInt32, aRwnd: UInt32, outbound: UInt16, inbound: UInt16, seq: UInt32, cookie: Data)?

        for attempt in 0..<5 {
            var initPayload = Data()
            initPayload.appendUInt32BE(tagLocal)
            initPayload.appendUInt32BE(Takion.aRwnd)
            initPayload.appendUInt16BE(0x64) // outbound streams
            initPayload.appendUInt16BE(0x64) // inbound streams
            initPayload.appendUInt32BE(tagLocal) // initial seq num
            try sendMessageChunk(tag: 0, keyPos: 0, type: .initial, flags: 0, payload: initPayload)
            NSLog("Takion sent init (attempt %d)", attempt + 1)

            if let ack = receiveInitAck() {
                initAckPayload = ack
                break
            }
        }
        guard let ack = initAckPayload else {
            throw TakionError.timeout
        }
        tagRemote = ack.tag

        for _ in 0..<5 {
            try sendMessageChunk(tag: tagRemote, keyPos: 0, type: .cookie, flags: 0, payload: ack.cookie)
            if receiveCookieAck() {
                return ack.cookie
            }
        }
        throw TakionError.timeout
    }

    private func receiveInitAck() -> (tag: UInt32, aRwnd: UInt32, outbound: UInt16, inbound: UInt16, seq: UInt32, cookie: Data)? {
        let deadline = Date().addingTimeInterval(5.0)
        while Date() < deadline {
            guard let datagram = try? sock.recv(4096, timeoutMs: 1000),
                  datagram.count > 1,
                  datagram[0] & 0xf == TakionPacketType.control.rawValue else { continue }
            guard let msg = parseMessage(Data(datagram.dropFirst())) else { continue }
            if msg.type == TakionChunkType.initAck.rawValue, msg.payload.count >= 48 {
                let p = msg.payload
                let tag = p.readUInt32BE(0)
                let aRwnd = p.readUInt32BE(4)
                let outbound = p.readUInt16BE(8)
                let inbound = p.readUInt16BE(10)
                let seq = p.readUInt32BE(12)
                let cookie = p.subdata(in: 16..<48)
                return (tag, aRwnd, outbound, inbound, seq, cookie)
            }
        }
        return nil
    }

    private func receiveCookieAck() -> Bool {
        let deadline = Date().addingTimeInterval(5.0)
        while Date() < deadline {
            guard let datagram = try? sock.recv(4096, timeoutMs: 1000),
                  datagram.count > 1,
                  datagram[0] & 0xf == TakionPacketType.control.rawValue else { continue }
            guard let msg = parseMessage(Data(datagram.dropFirst())) else { continue }
            if msg.type == TakionChunkType.cookieAck.rawValue {
                return true
            }
        }
        return false
    }

    // MARK: - Message framing

    /// 16-byte Takion message header: tag u32BE, mac (4B zeroed), keyPos u32BE,
    /// chunk type u8, chunk flags u8, payload_size+4 u16BE.
    private func messageHeader(tag: UInt32, keyPos: UInt64, chunkType: UInt8,
                               chunkFlags: UInt8, payloadSize: Int) -> Data {
        var buf = Data()
        buf.appendUInt32BE(tag)
        buf.append(contentsOf: [0, 0, 0, 0]) // gmac placeholder
        buf.appendUInt32BE(UInt32(truncatingIfNeeded: keyPos))
        buf.append(chunkType)
        buf.append(chunkFlags)
        buf.appendUInt16BE(UInt16(payloadSize + 4))
        return buf
    }

    private struct ParsedMessage {
        var tag: UInt32
        var keyPos: UInt32
        var type: UInt8
        var flags: UInt8
        var payload: Data
    }

    private func parseMessage(_ buf: Data) -> ParsedMessage? {
        guard buf.count >= 0x10 else { return nil }
        let tag = buf.readUInt32BE(0)
        let keyPos = buf.readUInt32BE(8)
        let type = buf[0xc]
        let flags = buf[0xd]
        let size = Int(buf.readUInt16BE(0xe))
        guard buf.count == size + 0xc else { return nil }
        let payload = size >= 4 ? buf.subdata(in: 0x10..<0x10 + size - 4) : Data()
        return ParsedMessage(tag: tag, keyPos: keyPos, type: type, flags: flags, payload: payload)
    }

    private func sendMessageChunk(tag: UInt32, keyPos: UInt64, type: TakionChunkType,
                                  flags: UInt8, payload: Data) throws {
        var buf = Data([0]) // CONTROL
        buf.append(messageHeader(tag: tag, keyPos: keyPos, chunkType: type.rawValue,
                                 chunkFlags: flags, payloadSize: payload.count))
        buf.append(payload)
        if gkcryptLocal != nil {
            var mutable = buf
            packetMac(&mutable, keyPos: keyPos)
            buf = mutable
        }
        try sock.send([UInt8](buf))
    }

    /// Packet MAC: 4-byte GMAC written in place at the packet-type-specific offset.
    private func packetMac(_ buf: inout Data, keyPos: UInt64) {
        guard let crypt = gkcryptLocal, !buf.isEmpty else { return }
        let baseType = buf[0] & 0xf
        let macOffset: Int
        let keyPosOffset: Int?
        switch baseType {
        case TakionPacketType.control.rawValue:
            macOffset = 5; keyPosOffset = 9
        case TakionPacketType.video.rawValue, TakionPacketType.audio.rawValue:
            macOffset = 0xa; keyPosOffset = 0xe
        case TakionPacketType.congestion.rawValue:
            macOffset = 7; keyPosOffset = 0xb
        default:
            return
        }
        guard buf.count >= macOffset + 4 else { return }
        for i in 0..<4 { buf[macOffset + i] = 0 }
        var savedKeyPos = [UInt8](repeating: 0, count: 4)
        if let kpo = keyPosOffset, buf.count >= kpo + 4 {
            savedKeyPos = [UInt8](buf[kpo..<(kpo + 4)])
            for i in 0..<4 { buf[kpo + i] = 0 }
        }
        let mac = crypt.gmac(keyPos: keyPos, data: buf)
        for i in 0..<4 { buf[macOffset + i] = mac[i] }
        if let kpo = keyPosOffset {
            for i in 0..<4 { buf[kpo + i] = savedKeyPos[i] }
        }
    }

    /// Advance the local key position exactly like chiaki does.
    private func advanceKeyPos(dataSize: Int) -> UInt64 {
        let size = dataSize + dataSize % 16
        let cur = keyPosLocal
        keyPosLocal = cur + UInt64(size)
        return cur
    }

    // MARK: - DATA messages (BIG/BANG, heartbeat, acks...)

    func sendMessageData(payload: Data, channel: UInt16, chunkFlags: UInt8 = 1) throws {
        guard gkcryptLocal != nil else { return }
        let keyPos = advanceKeyPos(dataSize: payload.count)
        var buf = Data([0]) // CONTROL
        buf.append(messageHeader(tag: tagRemote, keyPos: keyPos,
                                 chunkType: TakionChunkType.data.rawValue,
                                 chunkFlags: chunkFlags,
                                 payloadSize: 9 + payload.count))
        buf.appendUInt32BE(seqNumLocal)
        seqNumLocal &+= 1
        buf.appendUInt16BE(channel)
        buf.appendUInt16BE(0)
        buf.append(0)
        buf.append(payload)
        var mutable = buf
        packetMac(&mutable, keyPos: keyPos)
        try sock.send([UInt8](mutable))
    }

    func sendProtobufData(_ pb: Data, channel: UInt16) throws {
        try sendMessageData(payload: pb, channel: channel, chunkFlags: 1)
    }

    func sendBig(_ pb: Data) throws {
        try sendMessageData(payload: pb, channel: 1, chunkFlags: 1)
    }

    func sendHeartbeat() throws {
        // HEARTBEAT (PayloadType 3) as a protobuf TakionMessage
        let pb = Data(TakionMessage.encode(type: .heartbeat, payloadField: nil, payload: nil))
        try sendMessageData(payload: pb, channel: 1, chunkFlags: 1)
    }

    func sendIdrRequest() throws {
        // IDRREQUEST (PayloadType 25) on channel 2
        let pb = Data(TakionMessage.encode(type: .idrRequest, payloadField: nil, payload: nil))
        try sendMessageData(payload: pb, channel: 2, chunkFlags: 1)
    }

    func sendStreamInfoAck() throws {
        // STREAMINFOACK (PayloadType 14) on channel 9
        let pb = Data(TakionMessage.encode(type: .streamInfoAck, payloadField: nil, payload: nil))
        try sendMessageData(payload: pb, channel: 9, chunkFlags: 1)
    }

    func sendDisconnect(reason: String = "Client Disconnecting") throws {
        // DISCONNECT (PayloadType 8) + disconnect_payload f2 { 1: string }
        let sub = PBWriter()
        sub.putString(1, reason)
        let pb = Data(TakionMessage.encode(type: .disconnect, payloadField: 10, payload: sub.bytes))
        try sendMessageData(payload: pb, channel: 1, chunkFlags: 1)
    }

    func sendDataAck(seqNum: UInt32) throws {
        guard gkcryptLocal != nil else { return }
        let keyPos = advanceKeyPos(dataSize: 12)
        var buf = Data([0]) // CONTROL
        buf.append(messageHeader(tag: tagRemote, keyPos: keyPos,
                                 chunkType: TakionChunkType.dataAck.rawValue,
                                 chunkFlags: 0, payloadSize: 0xc))
        buf.appendUInt32BE(seqNum)
        buf.appendUInt32BE(Takion.aRwnd)
        buf.appendUInt16BE(0) // gap
        buf.appendUInt16BE(0) // duplicate
        var mutable = buf
        packetMac(&mutable, keyPos: keyPos)
        try sock.send([UInt8](mutable))
    }

    // MARK: - Feedback packets (client → console)

    /// Feedback state packet (type 6): [0]=6, seq u16BE, count-1 (=0), keyPos u32BE, gmac 4B, payload.
    func sendFeedbackState(seqNum: UInt16, payload: Data) {
        guard let crypt = gkcryptLocal else { return }
        var buf = Data([6])
        buf.appendUInt16BE(seqNum)
        buf.append(0) // one state in packet less one
        buf.appendUInt32BE(0) // key pos placeholder
        buf.append(contentsOf: [0, 0, 0, 0]) // gmac placeholder
        buf.append(payload)
        let payloadSize = payload.count
        let keyPos = advanceKeyPos(dataSize: payloadSize + 16)
        var encrypted = payload
        crypt.applyKeyStream(keyPos: keyPos + 16, data: &encrypted)
        buf.replaceSubrange(12..<(12 + payloadSize), with: encrypted)
        buf.replaceSubrange(4..<8, with: u32BE(UInt32(truncatingIfNeeded: keyPos)))
        let mac = crypt.gmac(keyPos: keyPos, data: buf)
        for i in 0..<4 { buf[8 + i] = mac[i] }
        try? sock.send([UInt8](buf))
    }

    /// Feedback history packet (type 1): [0]=1, seq u16BE, eventCount-1, keyPos, gmac, events.
    func sendFeedbackHistory(seqNum: UInt16, eventCount: UInt8, payload: Data) {
        guard let crypt = gkcryptLocal else { return }
        var buf = Data([1])
        buf.appendUInt16BE(seqNum)
        buf.append(eventCount > 0 ? eventCount - 1 : 0)
        buf.appendUInt32BE(0) // key pos placeholder
        buf.append(contentsOf: [0, 0, 0, 0]) // gmac placeholder
        buf.append(payload)
        let payloadSize = payload.count
        let keyPos = advanceKeyPos(dataSize: payloadSize + 16)
        var encrypted = payload
        crypt.applyKeyStream(keyPos: keyPos + 16, data: &encrypted)
        buf.replaceSubrange(12..<(12 + payloadSize), with: encrypted)
        buf.replaceSubrange(4..<8, with: u32BE(UInt32(truncatingIfNeeded: keyPos)))
        let mac = crypt.gmac(keyPos: keyPos, data: buf)
        for i in 0..<4 { buf[8 + i] = mac[i] }
        try? sock.send([UInt8](buf))
    }

    /// Congestion packet (type 5, 15 bytes): word_0=0, received u16, lost u16, gmac, keyPos.
    func sendCongestion(received: UInt16, lost: UInt16) {
        guard gkcryptLocal != nil else { return }
        let keyPos = advanceKeyPos(dataSize: 15)
        var buf = Data([5])
        buf.appendUInt16BE(0) // word_0
        buf.appendUInt16BE(received)
        buf.appendUInt16BE(lost)
        buf.append(contentsOf: [0, 0, 0, 0]) // gmac placeholder
        buf.appendUInt32BE(UInt32(truncatingIfNeeded: keyPos))
        var mutable = buf
        packetMac(&mutable, keyPos: keyPos)
        try? sock.send([UInt8](mutable))
    }

    // MARK: - Receive loop

    /// Process one datagram. Returns false on timeout.
    func receiveOnce(timeoutMs: Int) throws -> Bool {
        guard let datagram = try? sock.recv(2048, timeoutMs: timeoutMs) else {
            return false
        }
        handleDatagram(Data(datagram))
        return true
    }

    private func handleDatagram(_ buf: Data) {
        guard !buf.isEmpty else { return }
        let baseType = buf[0] & 0xf
        switch baseType {
        case TakionPacketType.control.rawValue:
            guard let msg = parseMessage(Data(buf.dropFirst())) else { return }
            onControlMessage?(msg.keyPos, messagePayload(msg: msg))
        case TakionPacketType.video.rawValue, TakionPacketType.audio.rawValue:
            if let packet = parseAV(buf) {
                onAVPacket?(packet)
            }
        default:
            break
        }
    }

    private func messagePayload(msg: ParsedMessage) -> Data {
        // Re-encode type+flags+payload for the caller
        var out = Data()
        out.append(msg.type)
        out.append(msg.flags)
        out.append(msg.payload)
        return out
    }

    // MARK: - AV packet parse (v9)

    private func parseAV(_ buf: Data) -> TakionAVPacket? {
        let baseType = buf[0] & 0xf
        guard baseType == 2 || baseType == 3 else { return nil }
        let isVideo = baseType == 2
        let minHeader = isVideo ? 21 : 19
        guard buf.count >= minHeader + 1 else { return nil }

        let packetIndex = buf.readUInt16BE(1)
        let frameIndex = buf.readUInt16BE(3)
        let dword = buf.readUInt32BE(5)
        var unitIndex: UInt16
        var unitsTotal: UInt16
        var unitsFEC: UInt16
        if isVideo {
            unitIndex = UInt16((dword >> 0x15) & 0x7ff)
            unitsTotal = UInt16(((dword >> 0xa) & 0x7ff) + 1)
            unitsFEC = UInt16(dword & 0x3ff)
        } else {
            unitIndex = UInt16((dword >> 0x18) & 0xff)
            unitsTotal = UInt16(((dword >> 0x10) & 0xff) + 1)
            unitsFEC = UInt16(dword & 0xffff)
        }
        let codec = buf[9]
        let keyPos = UInt64(buf.readUInt32BE(14))

        var dataStart = isVideo ? 21 : 19
        // uses_nalu_info_structs: type byte high nibble bit 4
        if (buf[0] >> 4) & 1 != 0 {
            dataStart += 3
        }
        guard buf.count > dataStart else { return nil }
        let data = buf.subdata(in: dataStart..<buf.count)

        return TakionAVPacket(isVideo: isVideo,
                              packetIndex: packetIndex,
                              frameIndex: frameIndex,
                              unitIndex: unitIndex,
                              unitsInFrameTotal: unitsTotal,
                              unitsInFrameFEC: unitsFEC,
                              codec: codec,
                              keyPos: keyPos,
                              data: data)
    }
}

// MARK: - Data helpers

private func u32BE(_ v: UInt32) -> Data {
    Data([UInt8(v >> 24), UInt8(v >> 16), UInt8(v >> 8), UInt8(v)])
}

extension Data {
    mutating func appendUInt8(_ v: UInt8) { append(v) }

    mutating func appendUInt16BE(_ v: UInt16) {
        append(UInt8(v >> 8))
        append(UInt8(v & 0xff))
    }

    mutating func appendUInt32BE(_ v: UInt32) {
        append(UInt8(v >> 24))
        append(UInt8((v >> 16) & 0xff))
        append(UInt8((v >> 8) & 0xff))
        append(UInt8(v & 0xff))
    }

    func readUInt16BE(_ offset: Int) -> UInt16 {
        guard count >= offset + 2 else { return 0 }
        return (UInt16(self[offset]) << 8) | UInt16(self[offset + 1])
    }

    func readUInt32BE(_ offset: Int) -> UInt32 {
        guard count >= offset + 4 else { return 0 }
        return (UInt32(self[offset]) << 24) | (UInt32(self[offset + 1]) << 16)
            | (UInt32(self[offset + 2]) << 8) | UInt32(self[offset + 3])
    }
}
