//  PSCtrl.swift
//  MGPlay
//
//  The "ctrl" TCP channel (port 9295): login, session id, heartbeats
//  and remote commands (go home, mic, login PIN).
//

import Foundation

enum CtrlMessageType: UInt16 {
    case displayA = 0x1
    case loginPinReq = 0x4
    case login = 0x5
    case keyboardEnable = 0xd
    case goHome = 0x14
    case displayB = 0x16
    case micConnect = 0x30
    case sessionId = 0x33
    case switchToStream = 0x34
    case micToggle = 0x36
    case gotoBed = 0x50
    case heartbeatReq = 0xfe
    case heartbeatRep = 0x1fe
    case loginPinRep = 0x8004
    case displayDevices = 0x910
}

final class PSCtrl {
    var onLoginSuccess: (() -> Void)?
    var onLoginPinRequired: (() -> Void)?
    var onLoginPinIncorrect: (() -> Void)?
    var onSessionId: ((String) -> Void)?
    var onSwitchToStream: (() -> Void)?
    var onClosed: ((String?) -> Void)?

    private var tcp = TCPClient()
    private var rpcrypt: RPCrypt
    private let host: String
    private let target: PS4Target
    private let registKey: [UInt8]
    private let did: [UInt8]

    private var counterLocal: UInt64 = 0
    private var counterRemote: UInt64 = 0
    private var recvBuffer: [UInt8] = []
    private let sendQueue = DispatchQueue(label: "mgplay.ctrl.send")
    private let recvQueue = DispatchQueue(label: "mgplay.ctrl.recv")
    private var running = false

    init(host: String, target: PS4Target, registKey: [UInt8], rpcrypt: RPCrypt, did: [UInt8]) {
        self.host = host
        self.target = target
        self.registKey = registKey
        self.rpcrypt = rpcrypt
        self.did = did
    }

    // MARK: - Connect + login

    func connectAndLogin(timeoutMs: Int = 8000) throws {
        try tcp.connect(host: host, port: 9295, timeoutMs: timeoutMs)

        // RP-Auth: rpcrypt-encrypted regist key, counter 0
        let authEnc = rpcrypt.encrypt(counter: counterLocal, registKey); counterLocal += 1
        let authB64 = Bytes.base64(authEnc)

        // RP-Did: rpcrypt-encrypted device id, counter 1
        let didEnc = rpcrypt.encrypt(counter: counterLocal, did); counterLocal += 1
        let didB64 = Bytes.base64(didEnc)

        // RP-OSType: rpcrypt-encrypted "Win10.0.0\0", counter 2
        let osType: [UInt8] = Array("Win10.0.0".utf8) + [0]
        let osEnc = rpcrypt.encrypt(counter: counterLocal, osType); counterLocal += 1
        let osB64 = Bytes.base64(osEnc)

        // RP-StartBitrate (firmware >= 8.0): encrypted 4 zero bytes, counter 3
        var extraHeaders = ""
        if !target.isPre10 {
            let bitrate = [UInt8](repeating: 0, count: 4)
            let bitrateEnc = rpcrypt.encrypt(counter: counterLocal, bitrate); counterLocal += 1
            extraHeaders += "RP-StartBitrate: \(Bytes.base64(bitrateEnc))\r\n"
        }

        let path = target.isPre10 ? "/sce/rp/session/ctrl" : "/sie/ps4/rp/sess/ctrl"
        let request = """
        GET \(path) HTTP/1.1\r
        Host: \(host):9295\r
        User-Agent: remoteplay Windows\r
        Connection: keep-alive\r
        Content-Length: 0\r
        RP-Auth: \(authB64)\r
        RP-Version: \(target.rpVersionString)\r
        RP-Did: \(didB64)\r
        RP-ControllerType: 3\r
        RP-ClientType: 11\r
        RP-OSType: \(osB64)\r
        RP-ConPath: 1\r
        \(extraHeaders)\r

        """
        try tcp.sendAll([UInt8](request.utf8), timeoutMs: timeoutMs)

        // Response
        var buffer: [UInt8] = []
        var head: (msg: HTTPMessage, consumed: Int)?
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000)
        while head == nil && Date() < deadline {
            let chunk = try tcp.recvSome(2048, timeoutMs: timeoutMs)
            buffer.append(contentsOf: chunk)
            head = HTTPParser.parseHead(buffer)
        }
        guard let parsed = head else {
            throw NetError.connectFailed("no ctrl response")
        }
        guard parsed.msg.statusCode == 200 else {
            throw NetError.connectFailed("ctrl login HTTP \(parsed.msg.statusCode)")
        }

        // Any bytes after the head are already ctrl messages
        recvBuffer = Array(buffer[parsed.consumed...])

        running = true
        recvQueue.async { [weak self] in
            self?.recvLoop()
        }
    }

    // MARK: - Message loop

    private func recvLoop() {
        while running {
            // Parse complete messages from the buffer
            while recvBuffer.count >= 8 {
                let payloadSize = Int(recvBuffer.u32BE(0))
                guard recvBuffer.count >= 8 + payloadSize else { break }
                let type = recvBuffer.u16BE(4)
                var payload = Array(recvBuffer[8..<(8 + payloadSize)])
                recvBuffer.removeFirst(8 + payloadSize)
                if !payload.isEmpty {
                    payload = rpcrypt.decrypt(counter: counterRemote, payload)
                    counterRemote += 1
                }
                handle(type: type, payload: payload)
            }

            do {
                let chunk = try tcp.recvSome(4096, timeoutMs: 500)
                recvBuffer.append(contentsOf: chunk)
            } catch NetError.timeout {
                continue
            } catch {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, self.running else { return }
                    self.running = false
                    self.onClosed?("Control channel closed")
                }
                return
            }
        }
    }

    private func handle(type: UInt16, payload: [UInt8]) {
        guard let kind = CtrlMessageType(rawValue: type) else { return }
        switch kind {
        case .login:
            if let state = payload.first {
                if state == 0 {
                    DispatchQueue.main.async { self.onLoginSuccess?() }
                } else if state == 1 {
                    DispatchQueue.main.async { self.onLoginPinIncorrect?() }
                }
            }
        case .loginPinReq:
            DispatchQueue.main.async { self.onLoginPinRequired?() }
        case .sessionId:
            // payload[0] is a size marker (usually 0x4a), the rest is the id
            if payload.count > 2 {
                let idData = Array(payload[1...])
                if let id = String(data: Data(idData), encoding: .utf8),
                   id.count >= 24,
                   id.allSatisfy({ $0.isLetter || $0.isNumber }) {
                    DispatchQueue.main.async { self.onSessionId?(id) }
                }
            }
        case .switchToStream:
            DispatchQueue.main.async { self.onSwitchToStream?() }
        case .heartbeatReq:
            send(type: .heartbeatRep, payload: [])
        default:
            break
        }
    }

    // MARK: - Sending

    func send(type: CtrlMessageType, payload: [UInt8]) {
        sendQueue.async { [weak self] in
            guard let self = self, self.running else { return }
            var enc: [UInt8] = []
            if !payload.isEmpty {
                enc = self.rpcrypt.encrypt(counter: self.counterLocal, payload)
                self.counterLocal += 1
            }
            var packet = [UInt8]()
            packet.appendU32BE(UInt32(payload.count))
            packet.appendU16BE(type.rawValue)
            packet.appendU16BE(0)
            packet.append(contentsOf: enc)
            try? self.tcp.sendAll(packet, timeoutMs: 3000)
        }
    }

    func sendLoginPin(_ pin: String) {
        send(type: .loginPinRep, payload: Array(pin.utf8))
    }

    func goHome() {
        send(type: .goHome, payload: [])
    }

    func disconnect() {
        running = false
        tcp.closeConnection()
    }
}
