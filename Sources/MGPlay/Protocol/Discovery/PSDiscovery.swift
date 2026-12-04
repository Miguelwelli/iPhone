//  PSDiscovery.swift
//  MGPlay
//
//  Console discovery (UDP broadcast, port 987) and Wake-on-LAN,
//  matching the PS4 device discovery protocol.
//

import Foundation

struct DiscoveredConsole: Identifiable, Hashable {
    let id: String            // host-id (MAC-ish)
    var host: String          // IP address
    var hostName: String
    var hostType: String
    var systemVersion: String
    var requestPort: UInt16
    var runningAppName: String
    var runningAppTitleId: String
    var state: String         // "ready" | "standby" | "unknown"

    var isPS4: Bool { hostType.uppercased().contains("PS4") || !hostType.uppercased().contains("PS5") }
}

enum PSDiscovery {
    static let discoveryPort: UInt16 = 987
    static let protocolVersionPS4 = "00020020"

    /// Broadcast a SRCH packet and collect answers for `durationMs`.
    static func discover(durationMs: Int = 2500) -> [DiscoveredConsole] {
        let sock = UDPSocket()
        var found: [String: DiscoveredConsole] = [:]
        do {
            try sock.open(broadcast: true)
            try sock.bind(port: 0)
            var packet = [UInt8]("SRCH * HTTP/1.1\ndevice-discovery-protocol-version:\(protocolVersionPS4)\n".utf8)
            packet.append(0) // trailing NUL
            try sock.sendTo(packet, host: "255.255.255.255", port: discoveryPort)

            let deadline = Date().addingTimeInterval(Double(durationMs) / 1000)
            while Date() < deadline {
                let remaining = Int(max(0, deadline.timeIntervalSinceNow * 1000))
                guard remaining > 0 else { break }
                do {
                    let (data, host) = try sock.recvFrom(2048, timeoutMs: min(remaining, 300))
                    if let console = parseResponse(data, host: host) {
                        found[console.id] = console
                    }
                } catch { /* timeout keeps polling */ }
            }
        } catch {
            // discovery failed; return what we have
        }
        sock.closeSocket()
        return Array(found.values).sorted { $0.hostName < $1.hostName }
    }

    static func parseResponse(_ data: [UInt8], host: String) -> DiscoveredConsole? {
        guard let (msg, _) = HTTPParser.parseHead(data) else { return nil }
        let state: String
        switch msg.statusCode {
        case 200: state = "ready"
        case 620: state = "standby"
        default: state = "unknown"
        }
        let headerIds = msg.header("host-id") ?? UUID().uuidString
        return DiscoveredConsole(
            id: headerIds,
            host: host,
            hostName: msg.header("host-name") ?? "PlayStation",
            hostType: msg.header("host-type") ?? "PS4",
            systemVersion: msg.header("system-version") ?? "",
            requestPort: UInt16(msg.header("host-request-port") ?? "") ?? 9295,
            runningAppName: msg.header("running-app-name") ?? "",
            runningAppTitleId: msg.header("running-app-titleid") ?? "",
            state: state)
    }

    /// Wake a paired console from standby.
    /// `userCredential` is the registration key interpreted as hex (first 8 bytes).
    static func wake(host: String, registKey: [UInt8]) {
        let keyPrefix = Array(registKey.prefix(8))
        var credential: UInt64 = 0
        for b in keyPrefix { credential = credential << 8 | UInt64(b) }
        let text = """
        WAKEUP * HTTP/1.1\n\
        client-type:vr\n\
        auth-type:R\n\
        model:w\n\
        app-type:r\n\
        user-credential:\(credential)\n\
        device-discovery-protocol-version:\(protocolVersionPS4)\n
        """
        var packet = [UInt8](text.utf8)
        packet.append(0)
        let sock = UDPSocket()
        try? sock.open(broadcast: true)
        try? sock.sendTo(packet, host: host, port: discoveryPort)
        sock.closeSocket()
    }
}
