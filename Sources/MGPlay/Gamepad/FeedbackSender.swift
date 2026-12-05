//  FeedbackSender.swift
//  MGPlay
//
//  Sends controller input to the console: feedback state packets
//  (analog sticks / gyro / orientation) and feedback history packets
//  (button press/release events). Wire format follows chiaki.
//

import Foundation

/// A button/analog event as sent in a feedback history packet.
struct FeedbackHistoryEvent {
    var bytes: [UInt8]
}

enum FeedbackEventType {
    // face
    case cross, moon, box, pyramid
    // d-pad
    case dpadUp, dpadDown, dpadLeft, dpadRight
    // shoulders / triggers
    case l1, r1, l2, r2
    // clickable sticks
    case l3, r3
    // misc
    case options, share, touchpad, ps

    /// Fixed-code buttons: [0x80, code, state]; state-dependent buttons: [0x80, code].
    var fixedCode: UInt8? {
        switch self {
        case .cross: return 0x88
        case .moon: return 0x89
        case .box: return 0x8a
        case .pyramid: return 0x8b
        case .dpadUp: return 0x80
        case .dpadDown: return 0x81
        case .dpadLeft: return 0x82
        case .dpadRight: return 0x83
        case .l1: return 0x84
        case .r1: return 0x85
        case .l2: return 0x86
        case .r2: return 0x87
        default: return nil
        }
    }

    var pressCode: UInt8? {
        switch self {
        case .l3: return 0xaf
        case .r3: return 0xb0
        case .options: return 0xac
        case .share: return 0xad
        case .touchpad: return 0xb1
        case .ps: return 0xae
        default: return nil
        }
    }

    var releaseCode: UInt8? {
        switch self {
        case .l3: return 0x8f
        case .r3: return 0x90
        case .options: return 0x8c
        case .share: return 0x8d
        case .touchpad: return 0x91
        case .ps: return 0x8e
        default: return nil
        }
    }
}

final class FeedbackSender {
    private let takion: Takion
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "mgplay.feedback")

    private var controllerState = ControllerState.idle
    private var stateSeqNum: UInt16 = 0
    private var historySeqNum: UInt16 = 0

    // History buffer: last events re-sent in every packet (chiaki keeps 8)
    private var historyEvents: [FeedbackHistoryEvent] = []
    private static let historyResendCount = 8

    private var lastStateSentAt = Date.distantPast
    private var lastKeepaliveSentAt = Date()

    init(takion: Takion) {
        self.takion = takion
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + .milliseconds(8), repeating: .milliseconds(8))
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = t
        t.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    func setControllerState(_ state: ControllerState) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let previous = self.controllerState
            guard state != previous else { return }
            self.controllerState = state
            self.recordHistory(from: previous, to: state)
            self.stateDirty = true
        }
    }

    private var stateDirty = true

    // MARK: - Main loop (every 8 ms)

    private func tick() {
        let now = Date()
        if stateDirty || now.timeIntervalSince(lastStateSentAt) >= 0.2 {
            sendState()
            stateDirty = false
            lastStateSentAt = now
        }
    }

    // MARK: - Feedback state packet

    private func sendState() {
        var payload = Data()
        payload.append(0xa0)

        // gyro x/y/z: LE u16, range ±30
        appendLE(&payload, scaled: controllerState.gyroX, min: -30, max: 30)
        appendLE(&payload, scaled: controllerState.gyroY, min: -30, max: 30)
        appendLE(&payload, scaled: controllerState.gyroZ, min: -30, max: 30)
        // accel x/y/z: LE u16, range ±5
        appendLE(&payload, scaled: controllerState.accelX, min: -5, max: 5)
        appendLE(&payload, scaled: controllerState.accelY, min: -5, max: 5)
        appendLE(&payload, scaled: controllerState.accelZ, min: -5, max: 5)

        // compressed quaternion (x, y, z, w), 9-bit components
        let qc = FeedbackSender.compressQuat(
            x: controllerState.orientX, y: controllerState.orientY,
            z: controllerState.orientZ, w: controllerState.orientW)
        payload.append(UInt8(qc & 0xff))
        payload.append(UInt8((qc >> 8) & 0xff))
        payload.append(UInt8((qc >> 16) & 0xff))
        payload.append(UInt8((qc >> 24) & 0xff))

        // sticks: u16 BE
        payload.appendUInt16BE(UInt16(bitPattern: controllerState.leftX))
        payload.appendUInt16BE(UInt16(bitPattern: controllerState.leftY))
        payload.appendUInt16BE(UInt16(bitPattern: controllerState.rightX))
        payload.appendUInt16BE(UInt16(bitPattern: controllerState.rightY))

        takion.sendFeedbackState(seqNum: stateSeqNum, payload: payload)
        stateSeqNum &+= 1
    }

    private func appendLE(_ payload: inout Data, scaled value: Float, min: Float, max: Float) {
        let v = UInt16(truncatingIfNeeded: Int(0xffff * (value - min) / (max - min)))
        payload.append(UInt8(v & 0xff))
        payload.append(UInt8(v >> 8))
    }

    /// Quaternion smallest-three compression, matching chiaki's compress_quat.
    static func compressQuat(x: Float, y: Float, z: Float, w: Float) -> UInt32 {
        let q = [x, y, z, w]
        var largest = 0
        for i in 1..<4 where abs(q[i]) > abs(q[largest]) {
            largest = i
        }
        var r: UInt32 = UInt32(q[largest] < 0 ? 1 : 0) | (UInt32(largest) << 1)
        let sqrtHalf = Float(0.7071067811865476)
        for i in 0..<3 {
            let qi = i < largest ? i : i + 1
            var v = q[qi]
            if v < -sqrtHalf { v = -sqrtHalf }
            if v > sqrtHalf { v = sqrtHalf }
            v += sqrtHalf
            v *= Float(0x1ff) / (2.0 * sqrtHalf)
            r |= UInt32(v) << (3 + UInt32(i) * 9)
        }
        return r
    }

    // MARK: - History events

    private func recordHistory(from old: ControllerState, to new: ControllerState) {
        // Touch events first (chiaki order), then releases, presses, triggers.
        if old.touchActive != new.touchActive || old.touchX != new.touchX || old.touchY != new.touchY {
            if new.touchActive {
                pushTouch(down: new.touchActive, id: new.touchId, x: new.touchX, y: new.touchY)
            } else if old.touchActive {
                pushTouch(down: false, id: old.touchId, x: old.touchX, y: old.touchY)
            }
        }
        // Releases first, then presses, then analog triggers (chiaki order).
        for (type, mask) in buttonEventOrder {
            if old.buttons & mask != 0 && new.buttons & mask == 0 {
                pushEvent(type: type, pressed: false, analog: 0)
            }
        }
        for (type, mask) in buttonEventOrder {
            if old.buttons & mask == 0 && new.buttons & mask != 0 {
                pushEvent(type: type, pressed: true, analog: 0)
            }
        }
        if old.l2 != new.l2 {
            pushEvent(type: .l2, pressed: new.l2 > 0, analog: new.l2)
        }
        if old.r2 != new.r2 {
            pushEvent(type: .r2, pressed: new.r2 > 0, analog: new.r2)
        }
    }

    private var buttonEventOrder: [(FeedbackEventType, UInt32)] = [
        (.cross, ControllerButton.cross.rawValue),
        (.moon, ControllerButton.moon.rawValue),
        (.box, ControllerButton.box.rawValue),
        (.pyramid, ControllerButton.pyramid.rawValue),
        (.dpadUp, ControllerButton.dpadUp.rawValue),
        (.dpadDown, ControllerButton.dpadDown.rawValue),
        (.dpadLeft, ControllerButton.dpadLeft.rawValue),
        (.dpadRight, ControllerButton.dpadRight.rawValue),
        (.l1, ControllerButton.l1.rawValue),
        (.r1, ControllerButton.r1.rawValue),
        (.l3, ControllerButton.l3.rawValue),
        (.r3, ControllerButton.r3.rawValue),
        (.options, ControllerButton.options.rawValue),
        (.share, ControllerButton.share.rawValue),
        (.touchpad, ControllerButton.touchpad.rawValue),
        (.ps, ControllerButton.ps.rawValue),
    ]

    private func pushTouch(down: Bool, id: UInt8, x: UInt16, y: UInt16) {
        let event = FeedbackHistoryEvent(bytes: [
            down ? 0xd0 : 0xc0,
            id & 0x7f,
            UInt8(x >> 4),
            UInt8((x & 0xf) << 4) | UInt8(y >> 8),
            UInt8(y & 0xff),
        ])
        historySeqNum &+= 1
        historyEvents.append(event)
        if historyEvents.count > FeedbackSender.historyResendCount {
            historyEvents.removeFirst(historyEvents.count - FeedbackSender.historyResendCount)
        }
        sendHistoryPacket()
    }

    private func pushEvent(type: FeedbackEventType, pressed: Bool, analog: UInt8) {
        var event = FeedbackHistoryEvent(bytes: [0x80])
        if let code = type.fixedCode {
            event.bytes.append(code)
            event.bytes.append(pressed ? 0xff : 0x00)
        } else if let code = pressed ? type.pressCode : type.releaseCode {
            event.bytes.append(code)
        } else {
            return
        }
        historySeqNum &+= 1
        historyEvents.append(event)
        if historyEvents.count > FeedbackSender.historyResendCount {
            historyEvents.removeFirst(historyEvents.count - FeedbackSender.historyResendCount)
        }
        sendHistoryPacket()
    }

    private func sendHistoryPacket() {
        guard !historyEvents.isEmpty else { return }
        let payload = Data(historyEvents.flatMap { $0.bytes })
        takion.sendFeedbackHistory(seqNum: historySeqNum &- 1,
                                   eventCount: UInt8(historyEvents.count),
                                   payload: payload)
    }
}
