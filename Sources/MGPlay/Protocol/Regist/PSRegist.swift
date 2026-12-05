//  PSRegist.swift
//  MGPlay
//
//  Pairing ("registration") with a PS4 console over TCP port 9295,
//  faithful to the Remote Play registration protocol.
//

import Foundation

struct RegisteredHost {
    var target: PS4Target
    var nickname: String
    var mac: [UInt8]            // 6 bytes
    var registKey: [UInt8]      // 16 bytes ("RP-RegistKey")
    var rpKeyType: UInt32
    var rpKey: [UInt8]          // 16 bytes ("morning")
    var apSSID: String
    var apName: String

    var macString: String { mac.map { String(format: "%02x", $0) }.joined(separator: ":") }
}

enum PSRegistError: Error, LocalizedError {
    case searchFailed
    case connectFailed(String)
    case consoleRejected(String)
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .searchFailed:
            return "Console did not answer the pairing search. Keep the \"Add Device\" screen open on your PS4 (Settings > Remote Play Connection Settings > Add Device)."
        case .connectFailed(let m): return "Pairing connection failed: \(m)"
        case .consoleRejected(let m): return "Console rejected pairing: \(m)"
        case .invalidResponse(let m): return "Invalid pairing response: \(m)"
        }
    }
}

enum PSRegist {
    static let registPort: UInt16 = 9295

    /// Pair with the console at `host`.
    /// - Parameters:
    ///   - target: firmware target (from discovery system version)
    ///   - psnAccountId: 8-byte PSN account id (used on firmware >= 7.0)
    ///   - psnOnlineId: PSN online id string (used on firmware < 7.0)
    ///   - pin: the 8-digit PIN shown in the PS4 "Add Device" screen
    static func regist(host: String,
                       target: PS4Target,
                       psnAccountId: [UInt8]?,
                       psnOnlineId: String?,
                       pin: UInt32) throws -> RegisteredHost {
        // 1. UDP search ("SRC2") — the console only answers while the Add Device screen is open.
        try search(host: host)
        // The console doesn't accept the TCP request immediately after the search.
        Thread.sleep(forTimeInterval: 0.1)

        // 2. TCP connection
        let tcp = TCPClient()
        do {
            try tcp.connect(host: host, port: registPort, timeoutMs: 5000)
        } catch {
            throw PSRegistError.connectFailed(error.localizedDescription)
        }
        defer { tcp.closeConnection() }

        // 3. Build payload
        let ambassador = Bytes.random(count: 16)
        let (payload, crypt) = try buildPayload(target: target,
                                                ambassador: ambassador,
                                                pin: pin,
                                                psnAccountId: psnAccountId,
                                                psnOnlineId: psnOnlineId)

        // 4. Build request header (byte-exact format of the RP protocol)
        let path: String
        switch target {
        case .fwPre7, .fw7: path = "/sce/rp/regist"
        default: path = "/sie/ps4/rp/sess/rgst"
        }
        var header = "POST \(path) HTTP/1.1\r\n HTTP/1.1\r\n"
        header += "HOST: 10.0.2.15\r\n"
        header += "User-Agent: remoteplay Windows\r\n"
        header += "Connection: close\r\n"
        header += "Content-Length: \(payload.count)\r\n"
        if target != .fwPre7 {
            header += "RP-Version: \(target.rpVersionString)\r\n"
        }
        header += "\r\n"

        do {
            try tcp.sendAll([UInt8](header.utf8))
            try tcp.sendAll(payload)
        } catch {
            throw PSRegistError.connectFailed("send failed: \(error.localizedDescription)")
        }

        // 5. Receive response head
        var buffer: [UInt8] = []
        var head: (msg: HTTPMessage, consumed: Int)?
        let deadline = Date().addingTimeInterval(5)
        while head == nil && Date() < deadline {
            let chunk = try tcp.recvSome(1500, timeoutMs: 5000)
            buffer.append(contentsOf: chunk)
            head = HTTPParser.parseHead(buffer)
        }
        guard let parsed = head else {
            throw PSRegistError.invalidResponse("no HTTP response")
        }
        if parsed.msg.statusCode != 200 {
            let reason = parsed.msg.header("RP-Application-Reason") ?? "HTTP \(parsed.msg.statusCode)"
            throw PSRegistError.consoleRejected(reason)
        }
        let contentSize = Int(parsed.msg.header("Content-Length") ?? "0") ?? 0
        guard contentSize > 0 else {
            throw PSRegistError.invalidResponse("missing Content-Length")
        }

        // 6. Read body
        var body = Array(buffer[parsed.consumed...])
        while body.count < contentSize {
            let more = try tcp.recvSome(contentSize - body.count, timeoutMs: 5000)
            body.append(contentsOf: more)
        }
        body = Array(body.prefix(contentSize))

        // 7. Decrypt body with the regist crypt (counter 0)
        let plain = crypt.decrypt(counter: 0, body)

        // 8. Parse the response headers
        return try parseHost(target: target, payload: plain)
    }

    // MARK: -

    private static func search(host: String) throws {
        let sock = UDPSocket()
        defer { sock.closeSocket() }
        do {
            try sock.open()
            try sock.connect(host: host, port: registPort)
            try sock.send([UInt8]("SRC2".utf8 + [0]))
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                do {
                    let data = try sock.recv(256, timeoutMs: 3000)
                    if data.count >= 4, data[0] == UInt8(ascii: "R"), data[1] == UInt8(ascii: "E"),
                       data[2] == UInt8(ascii: "S"), data[3] == UInt8(ascii: "2") {
                        return
                    }
                    // any other datagram: keep waiting for RES2
                } catch {
                    break
                }
            }
        } catch {
            // fall through
        }
        throw PSRegistError.searchFailed
    }

    private static func buildPayload(target: PS4Target,
                                     ambassador: [UInt8],
                                     pin: UInt32,
                                     psnAccountId: [UInt8]?,
                                     psnOnlineId: String?) throws -> ([UInt8], RPCrypt) {
        let innerHeaderOff = 0x1e0
        var buf = [UInt8](repeating: UInt8(ascii: "A"), count: 0x400)

        let crypt: RPCrypt
        if target.isPre10 {
            crypt = RPCrypt.initRegistPre10(ambassador: ambassador, pin: pin)
            let aero = RPCrypt.aeropausePre10(ambassador: crypt.ambassador)
            buf.replaceSubrange(0x11c..<0x12c, with: aero)
        } else {
            // buf filled with 'A' (0x41) yields these offsets deterministically
            let key0Off = Int(buf[0x18D] & 0x1F)   // 0x41 & 0x1F == 1
            let key1Off = Int(buf[0] >> 3)          // 0x41 >> 3 == 8
            crypt = RPCrypt.initRegist(target: target, ambassador: ambassador, key0Off: key0Off, pin: pin)
            let aero = RPCrypt.aeropause(target: target, key1Off: key1Off, ambassador: ambassador)
            buf.replaceSubrange(0xc7..<0xcf, with: aero[8..<16])
            buf.replaceSubrange(0x191..<0x199, with: aero[0..<8])
        }

        // Inner header — match chiaki: older firmware prefers the online id when given.
        let inner: String
        if let onlineId = psnOnlineId, !onlineId.isEmpty, target.isPre10 {
            inner = "Client-Type: Windows\r\nNp-Online-Id: \(onlineId)\r\n"
        } else if let accountId = psnAccountId, accountId.count == 8 {
            let b64 = Bytes.base64(accountId)
            let clientType = target.isPre10
                ? "Windows"
                : "dabfa2ec873de5839bee8d3f4c0239c4282c07c25c6077a2931afcf0adc0d34f"
            inner = "Client-Type: \(clientType)\r\nNp-AccountId: \(b64)\r\n"
        } else if let onlineId = psnOnlineId, !onlineId.isEmpty {
            inner = "Client-Type: Windows\r\nNp-Online-Id: \(onlineId)\r\n"
        } else {
            throw PSRegistError.invalidResponse("missing PSN account id / online id")
        }

        let innerBytes = [UInt8](inner.utf8)
        let enc = crypt.encrypt(counter: 0, innerBytes)
        buf.replaceSubrange(innerHeaderOff..<(innerHeaderOff + innerBytes.count), with: enc)
        return (Array(buf[0..<(innerHeaderOff + innerBytes.count)]), crypt)
    }

    private static func parseHost(target: PS4Target, payload: [UInt8]) throws -> RegisteredHost {
        let headers = HTTPParser.parseHeaders(payload)

        func value(_ key: String) -> String? {
            headers.first { $0.key == key }?.value
        }

        guard let registKeyHex = value("PS4-RegistKey"), let registKey = Bytes.fromHex(registKeyHex),
              registKey.count == 16 else {
            throw PSRegistError.invalidResponse("missing PS4-RegistKey")
        }
        guard let rpKeyHex = value("RP-Key"), let rpKey = Bytes.fromHex(rpKeyHex), rpKey.count == 16 else {
            throw PSRegistError.invalidResponse("missing RP-Key")
        }
        guard let macHex = value("PS4-Mac"), let mac = Bytes.fromHex(macHex), mac.count == 6 else {
            throw PSRegistError.invalidResponse("missing PS4-Mac")
        }

        return RegisteredHost(
            target: target,
            nickname: value("PS4-Nickname") ?? "PS4",
            mac: mac,
            registKey: registKey,
            rpKeyType: UInt32(value("RP-KeyType") ?? "0") ?? 0,
            rpKey: rpKey,
            apSSID: value("AP-Ssid") ?? "",
            apName: value("AP-Name") ?? "")
    }
}
