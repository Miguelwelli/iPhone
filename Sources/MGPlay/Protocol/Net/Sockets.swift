//  Sockets.swift
//  MGPlay
//
//  Minimal BSD-socket helpers (TCP + UDP) used by the protocol layer,
//  plus the tiny HTTP header parser shared by discovery/regist/ctrl.
//

import Foundation
import Darwin

enum NetError: Error, LocalizedError {
    case socketCreate
    case connectFailed(String)
    case timeout
    case closed
    case sendFailed
    case invalidData

    var errorDescription: String? {
        switch self {
        case .socketCreate: return "Failed to create socket"
        case .connectFailed(let m): return "Connection failed: \(m)"
        case .timeout: return "Network timeout"
        case .closed: return "Connection closed"
        case .sendFailed: return "Send failed"
        case .invalidData: return "Invalid network data"
        }
    }
}

/// Blocking TCP client with timeouts. Run calls on a background thread.
final class TCPClient {
    private(set) var fd: Int32 = -1

    func connect(host: String, port: UInt16, timeoutMs: Int = 5000) throws {
        var hints = addrinfo(ai_flags: 0, ai_family: AF_UNSPEC, ai_socktype: SOCK_STREAM,
                             ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil,
                             ai_addr: nil, ai_next: nil)
        var result: UnsafeMutablePointer<addrinfo>?
        let portStr = String(port)
        guard getaddrinfo(host, portStr, &hints, &result) == 0, let first = result else {
            throw NetError.connectFailed("DNS resolution failed for \(host)")
        }
        defer { freeaddrinfo(result) }

        var lastErr = "no address"
        var ai: UnsafeMutablePointer<addrinfo>? = first
        while let info = ai {
            let sock = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
            if sock >= 0 {
                // non-blocking connect with timeout
                let flags = fcntl(sock, F_GETFL, 0)
                _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)
                let rc = Darwin.connect(sock, info.pointee.ai_addr, info.pointee.ai_addrlen)
                if rc == 0 {
                    _ = fcntl(sock, F_SETFL, flags)
                    self.fd = sock
                    setNoSigPipe(sock)
                    return
                }
                if errno == EINPROGRESS {
                    var wset = fd_set()
                    fdSet(sock, set: &wset)
                    var tv = timeval(tv_sec: timeoutMs / 1000, tv_usec: (__darwin_suseconds_t((timeoutMs % 1000) * 1000)))
                    let sel = select(sock + 1, nil, &wset, nil, &tv)
                    if sel > 0 {
                        var soError: Int32 = 0
                        var len = socklen_t(MemoryLayout<Int32>.size)
                        getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
                        if soError == 0 {
                            _ = fcntl(sock, F_SETFL, flags)
                            self.fd = sock
                            setNoSigPipe(sock)
                            return
                        }
                        lastErr = String(cString: strerror(soError))
                    } else {
                        lastErr = "timeout"
                    }
                } else {
                    lastErr = String(cString: strerror(errno))
                }
                close(sock)
            }
            ai = info.pointee.ai_next
        }
        throw NetError.connectFailed(lastErr)
    }

    private func setNoSigPipe(_ sock: Int32) {
        var on: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    func sendAll(_ data: [UInt8], timeoutMs: Int = 5000) throws {
        guard fd >= 0 else { throw NetError.closed }
        var sent = 0
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000)
        while sent < data.count {
            if Date() > deadline { throw NetError.timeout }
            let n = data.withUnsafeBufferPointer { buf in
                Darwin.send(fd, buf.baseAddress! + sent, data.count - sent, 0)
            }
            if n <= 0 {
                if n < 0 && errno == EINTR { continue }
                throw NetError.sendFailed
            }
            sent += n
        }
    }

    /// Receive exactly `count` bytes.
    func recvExact(_ count: Int, timeoutMs: Int = 5000) throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: count)
        var got = 0
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000)
        while got < count {
            if Date() > deadline { throw NetError.timeout }
            try waitReadable(timeoutMs: timeoutMs)
            let n = out.withUnsafeMutableBufferPointer { buf in
                Darwin.recv(fd, buf.baseAddress! + got, count - got, 0)
            }
            if n == 0 { throw NetError.closed }
            if n < 0 {
                if errno == EINTR || errno == EAGAIN { continue }
                throw NetError.closed
            }
            got += n
        }
        return out
    }

    /// Receive up to `maxCount` bytes (whatever is available).
    func recvSome(_ maxCount: Int, timeoutMs: Int = 5000) throws -> [UInt8] {
        try waitReadable(timeoutMs: timeoutMs)
        var out = [UInt8](repeating: 0, count: maxCount)
        let n = out.withUnsafeMutableBufferPointer { buf in
            Darwin.recv(fd, buf.baseAddress!, maxCount, 0)
        }
        if n == 0 { throw NetError.closed }
        if n < 0 {
            if errno == EAGAIN { throw NetError.timeout }
            throw NetError.closed
        }
        return Array(out[0..<n])
    }

    func waitReadable(timeoutMs: Int) throws {
        var rset = fd_set()
        fdSet(fd, set: &rset)
        var tv = timeval(tv_sec: timeoutMs / 1000, tv_usec: (__darwin_suseconds_t((timeoutMs % 1000) * 1000)))
        let sel = select(fd + 1, &rset, nil, nil, &tv)
        if sel == 0 { throw NetError.timeout }
        if sel < 0 { throw NetError.closed }
    }

    func closeConnection() {
        if fd >= 0 {
            close(fd)
            fd = -1
        }
    }

    deinit { closeConnection() }
}

/// Simple UDP socket wrapper.
final class UDPSocket {
    private(set) var fd: Int32 = -1

    func open(broadcast: Bool = false) throws {
        fd = socket(AF_INET, SOCK_DGRAM, 0)
        if fd < 0 { throw NetError.socketCreate }
        var on: Int32 = 1
        if broadcast {
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))
        }
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var buf: Int32 = 1 << 20
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &buf, socklen_t(MemoryLayout<Int32>.size))
    }

    func bind(port: UInt16) throws {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = INADDR_ANY.bigEndian
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if rc < 0 { throw NetError.socketCreate }
    }

    func connect(host: String, port: UInt16) throws {
        var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_DGRAM,
                             ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil,
                             ai_addr: nil, ai_next: nil)
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &result) == 0, let first = result else {
            throw NetError.connectFailed("DNS failed for \(host)")
        }
        defer { freeaddrinfo(result) }
        let rc = Darwin.connect(fd, first.pointee.ai_addr, first.pointee.ai_addrlen)
        if rc < 0 { throw NetError.connectFailed(String(cString: strerror(errno))) }
    }

    func send(_ data: [UInt8]) throws {
        let n = data.withUnsafeBufferPointer { Darwin.send(fd, bufBase($0), data.count, 0) }
        if n < 0 { throw NetError.sendFailed }
    }

    func sendTo(_ data: [UInt8], host: String, port: UInt16) throws {
        var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_DGRAM,
                             ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil,
                             ai_addr: nil, ai_next: nil)
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &result) == 0, let first = result else {
            throw NetError.connectFailed("DNS failed for \(host)")
        }
        defer { freeaddrinfo(result) }
        let n = data.withUnsafeBufferPointer { buf in
            sendto(fd, buf.baseAddress, data.count, 0, first.pointee.ai_addr, first.pointee.ai_addrlen)
        }
        if n < 0 { throw NetError.sendFailed }
    }

    func recv(_ maxCount: Int, timeoutMs: Int) throws -> [UInt8] {
        var rset = fd_set()
        fdSet(fd, set: &rset)
        var tv = timeval(tv_sec: timeoutMs / 1000, tv_usec: (__darwin_suseconds_t((timeoutMs % 1000) * 1000)))
        let sel = select(fd + 1, &rset, nil, nil, &tv)
        if sel == 0 { throw NetError.timeout }
        if sel < 0 { throw NetError.closed }
        var out = [UInt8](repeating: 0, count: maxCount)
        let n = out.withUnsafeMutableBufferPointer { buf in
            recvfrom(fd, buf.baseAddress, maxCount, 0, nil, nil)
        }
        if n <= 0 { throw NetError.closed }
        return Array(out[0..<n])
    }

    func recvFrom(_ maxCount: Int, timeoutMs: Int) throws -> (data: [UInt8], host: String) {
        var rset = fd_set()
        fdSet(fd, set: &rset)
        var tv = timeval(tv_sec: timeoutMs / 1000, tv_usec: (__darwin_suseconds_t((timeoutMs % 1000) * 1000)))
        let sel = select(fd + 1, &rset, nil, nil, &tv)
        if sel == 0 { throw NetError.timeout }
        if sel < 0 { throw NetError.closed }
        var out = [UInt8](repeating: 0, count: maxCount)
        var addr = sockaddr_storage()
        var addrLen = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let n = out.withUnsafeMutableBufferPointer { buf in
            withUnsafeMutablePointer(to: &addr) { addrPtr in
                addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    recvfrom(fd, buf.baseAddress, maxCount, 0, sa, &addrLen)
                }
            }
        }
        if n <= 0 { throw NetError.closed }
        let host = withUnsafePointer(to: &addr) { ptr -> String in
            var h = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                getnameinfo(sa, addrLen, &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST)
            }
            return String(cString: h)
        }
        return (Array(out[0..<n]), host)
    }

    func closeSocket() {
        if fd >= 0 {
            close(fd)
            fd = -1
        }
    }

    deinit { closeSocket() }
}

private func bufBase(_ buf: UnsafeBufferPointer<UInt8>) -> UnsafeRawPointer {
    UnsafeRawPointer(buf.baseAddress!)
}

/// fd_set helpers (FD_SETSIZE macros are not usable from Swift).
func fdSet(_ fd: Int32, set: inout fd_set) {
    let intOffset = Int(fd / 32)
    let bitOffset = UInt32(fd % 32)
    withUnsafeMutableBytes(of: &set.fds_bits) { raw in
        let bits = raw.bindMemory(to: Int32.self)
        bits[intOffset] |= (1 << bitOffset)
    }
}

// MARK: - Minimal HTTP header parsing (chiaki-style "HTTP-like" responses)

struct HTTPMessage {
    var statusCode: Int = 0
    var statusLine: String = ""
    var headers: [(key: String, value: String)] = []
    var body: [UInt8] = []

    func header(_ name: String) -> String? {
        let lower = name.lowercased()
        return headers.first { $0.key.lowercased() == lower }?.value
    }
}

enum HTTPParser {
    /// Parse a response/request head (without body). `consumed` = bytes of the head.
    static func parseHead(_ data: [UInt8]) -> (msg: HTTPMessage, consumed: Int)? {
        // Find end of head: \r\n\r\n or \n\n
        var headEnd = -1
        var sepLen = 0
        var i = 0
        while i + 1 < data.count {
            if data[i] == 0x0a {
                if data[i + 1] == 0x0a {
                    headEnd = i; sepLen = 2; break
                }
                if i + 3 < data.count && data[i + 1] == 0x0d && data[i + 2] == 0x0a {
                    headEnd = i; sepLen = 4; break
                }
            }
            i += 1
        }
        if headEnd < 0 { return nil }
        guard let headStr = String(data: Data(data[0..<headEnd]), encoding: .utf8)
            ?? String(data: Data(data[0..<headEnd]), encoding: .isoLatin1) else { return nil }

        var msg = HTTPMessage()
        let lines = headStr.components(separatedBy: .newlines)
        if let first = lines.first {
            msg.statusLine = first
            let parts = first.split(separator: " ", maxSplits: 2).map(String.init)
            if parts.count >= 2, let code = Int(parts[1]) {
                msg.statusCode = code
            }
        }
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[trimmed.startIndex..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            msg.headers.append((key, value))
        }
        return (msg, headEnd + sepLen)
    }

    /// Parse chiaki-style headers-only payloads (regist response body).
    static func parseHeaders(_ data: [UInt8]) -> [(key: String, value: String)] {
        guard let str = String(data: Data(data), encoding: .utf8)
            ?? String(data: Data(data), encoding: .isoLatin1) else { return [] }
        var out: [(String, String)] = []
        for line in str.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: CharacterSet(charactersIn: "\r\0"))
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[trimmed.startIndex..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            out.append((key, value))
        }
        return out
    }
}
