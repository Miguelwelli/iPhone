//  Protobuf.swift
//  MGPlay
//
//  Minimal proto2 wire-format encoder/decoder for the Takion session
//  messages (see takion.proto in the protocol reference).
//

import Foundation

/// Protobuf wire types.
enum PBWire: UInt64 {
    case varint = 0
    case fixed64 = 1
    case bytes = 2
    case fixed32 = 5
}

struct PBField {
    var number: Int
    var wire: PBWire
    var varint: UInt64
    var data: [UInt8]
}

final class PBWriter {
    private(set) var bytes: [UInt8] = []

    func varint(_ v: UInt64) {
        var value = v
        repeat {
            var b = UInt8(value & 0x7f)
            value >>= 7
            if value != 0 { b |= 0x80 }
            bytes.append(b)
        } while value != 0
    }

    func tag(_ field: Int, _ wire: PBWire) {
        varint(UInt64(field) << 3 | wire.rawValue)
    }

    func putVarint(_ field: Int, _ value: UInt64) {
        tag(field, .varint)
        varint(value)
    }

    func putBool(_ field: Int, _ value: Bool) {
        putVarint(field, value ? 1 : 0)
    }

    func putBytes(_ field: Int, _ data: [UInt8]) {
        tag(field, .bytes)
        varint(UInt64(data.count))
        bytes.append(contentsOf: data)
    }

    func putString(_ field: Int, _ s: String) {
        putBytes(field, Array(s.utf8))
    }
}

final class PBReader {
    private let data: [UInt8]
    private var pos = 0

    init(_ data: [UInt8]) {
        self.data = data
    }

    var atEnd: Bool { pos >= data.count }

    func readVarint() -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while pos < data.count {
            let b = data[pos]
            pos += 1
            result |= UInt64(b & 0x7f) << shift
            if b & 0x80 == 0 { return result }
            shift += 7
            if shift > 63 { return nil }
        }
        return nil
    }

    /// Read the next field; returns nil at end or on malformed data.
    func readField() -> PBField? {
        guard let tag = readVarint() else { return nil }
        let number = Int(tag >> 3)
        let wire = PBWire(rawValue: tag & 0x7) ?? .bytes
        switch wire {
        case .varint:
            guard let v = readVarint() else { return nil }
            return PBField(number: number, wire: wire, varint: v, data: [])
        case .bytes:
            guard let len = readVarint(), pos + Int(len) <= data.count else { return nil }
            let d = Array(data[pos..<pos + Int(len)])
            pos += Int(len)
            return PBField(number: number, wire: wire, varint: 0, data: d)
        case .fixed32:
            guard pos + 4 <= data.count else { return nil }
            var v: UInt64 = 0
            for i in 0..<4 { v |= UInt64(data[pos + i]) << (8 * UInt64(i)) }
            pos += 4
            return PBField(number: number, wire: wire, varint: v, data: [])
        case .fixed64:
            guard pos + 8 <= data.count else { return nil }
            var v: UInt64 = 0
            for i in 0..<8 { v |= UInt64(data[pos + i]) << (8 * UInt64(i)) }
            pos += 8
            return PBField(number: number, wire: wire, varint: v, data: [])
        }
    }

    /// Parse a whole message into a field map (last wins).
    static func parse(_ data: [UInt8]) -> [Int: PBField] {
        let reader = PBReader(data)
        var out: [Int: PBField] = [:]
        while let f = reader.readField() {
            out[f.number] = f
        }
        return out
    }
}

// MARK: - Takion message helpers

enum TakionPayloadType: UInt64 {
    case big = 0
    case bang = 1
    case info = 2
    case heartbeat = 3
    case packetLoss = 4
    case corruptFrame = 5
    case cursor = 6
    case timer = 7
    case disconnect = 8
    case log = 9
    case headerRequest = 10
    case debug = 11
    case senkusha = 12
    case streamInfo = 13
    case streamInfoAck = 14
    case xmbCommand = 15
    case connectionQuality = 16
    case clientMetric = 17
    case playTimeLeft = 18
    case serverMessage = 19
    case fpsChange = 20
    case controllerConnection = 21
    case clientInfo = 22
    case videoCapture = 23
    case audioCapture = 24
    case idrRequest = 25
    case gkTrace = 26
    case periodicTimestamp = 27
    case serverSettings = 28
    case directMessage = 29
    case micConnection = 30
    case takionProtocolRequest = 31
    case takionProtocolRequestAck = 32
}

enum TakionMessage {
    /// Encode a TakionMessage with the given type and pre-encoded payload sub-message.
    static func encode(type: TakionPayloadType, payloadField: Int?, payload: [UInt8]?) -> [UInt8] {
        let w = PBWriter()
        w.putVarint(1, type.rawValue)
        if let field = payloadField, let payload = payload {
            w.putBytes(field, payload)
        }
        return w.bytes
    }

    /// Decode top-level fields (1 = type, others = payloads).
    static func decode(_ data: [UInt8]) -> (type: TakionPayloadType?, fields: [Int: PBField]) {
        let fields = PBReader.parse(data)
        let type = fields[1].flatMap { TakionPayloadType(rawValue: $0.varint) }
        return (type, fields)
    }
}

/// Field-number constants for the payload sub-messages we use.
enum PBFieldNum {
    // BigPayload
    static let bigClientVersion = 1
    static let bigSessionKey = 2
    static let bigLaunchSpec = 3
    static let bigEncryptedKey = 4
    static let bigEcdhPubKey = 5
    static let bigEcdhSig = 6

    // BangPayload
    static let bangServerVersion = 1
    static let bangToken = 2
    static let bangEncryptedKeyAccepted = 3
    static let bangVersionAccepted = 4
    static let bangSessionKey = 5
    static let bangExtendedInfo = 6
    static let bangServerVersionString = 7
    static let bangEcdhPubKey = 8
    static let bangEcdhSig = 9

    // StreamInfoPayload
    static let streamInfoResolution = 1
    static let streamInfoAudioHeader = 2
    static let streamInfoStartTimeout = 3
    static let streamInfoAfkTimeout = 4
    static let streamInfoAfkTimeoutDisconnect = 5
    static let streamInfoCongestionInterval = 6
    static let streamInfoAudioChannel = 7

    // ResolutionPayload
    static let resolutionWidth = 1
    static let resolutionHeight = 2
    static let resolutionVideoHeader = 3

    // DisconnectPayload
    static let disconnectReason = 1
    static let disconnectExtendedInfo = 2

    // CorruptFramePayload
    static let corruptStart = 1
    static let corruptEnd = 2

    // ControllerConnectionPayload
    static let controllerConnectionId = 1
    static let controllerConnectionConnected = 2
    static let controllerConnectionType = 3

    // XmbCommandPayload
    static let xmbCommand = 1
    static let xmbPlayerId = 2

    // TimerPayload
    static let timerSecondsLeft = 1
    static let timerTotalSeconds = 2

    // PlayTimeLeftPayload
    static let playTimeLeft = 1
    static let playTimeReason = 2

    // ServerMessagePayload
    static let serverMessagePayload = 1

    // FpsChangePayload
    static let fpsChangeFps = 1
}
