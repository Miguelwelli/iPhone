//  CryptoSupport.swift
//  MGPlay
//
//  Thin wrappers over CommonCrypto used by the PS4 Remote Play protocol:
//  AES-128 (ECB / CFB128), HMAC-SHA256, SHA-256, plus hex/random helpers.
//

import Foundation
import CommonCrypto
import Security

enum AES128 {
    /// Encrypt/decrypt one or more 16-byte blocks with AES-128-ECB (no padding).
    static func ecb(key: [UInt8], _ input: [UInt8]) -> [UInt8] {
        precondition(key.count == 16 && input.count % 16 == 0)
        var out = [UInt8](repeating: 0, count: input.count)
        let outCount = out.count
        var moved = 0
        let status = input.withUnsafeBufferPointer { inBuf in
            out.withUnsafeMutableBufferPointer { outBuf in
                key.withUnsafeBufferPointer { keyBuf in
                    CCCrypt(CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES128),
                            CCOptions(kCCOptionECBMode),
                            keyBuf.baseAddress, key.count,
                            nil,
                            inBuf.baseAddress, input.count,
                            outBuf.baseAddress, outCount,
                            &moved)
                }
            }
        }
        precondition(status == CCCryptorStatus(kCCSuccess), "AES-ECB failed: \(status)")
        return out
    }

    /// AES-128-CFB128. `encrypt` == true for encrypt, false for decrypt.
    /// CFB128 uses the AES block cipher in the same direction for both.
    static func cfb128(key: [UInt8], iv: [UInt8], encrypt: Bool, _ input: [UInt8]) -> [UInt8] {
        precondition(key.count == 16 && iv.count == 16)
        var out = [UInt8](repeating: 0, count: input.count)
        var cryptor: CCCryptorRef?
        var ivMut = iv
        let rc = CCCryptorCreateWithMode(
            CCOperation(encrypt ? kCCEncrypt : kCCDecrypt),
            CCMode(kCCModeCFB),
            CCAlgorithm(kCCAlgorithmAES128),
            CCPadding(ccNoPadding),
            &ivMut,
            key, key.count,
            nil, 0, 0, 0,
            &cryptor)
        guard rc == CCCryptorStatus(kCCSuccess), let ref = cryptor else {
            return out
        }
        defer { CCCryptorRelease(ref) }
        var moved = 0
        let outCount = out.count
        if !input.isEmpty {
            _ = input.withUnsafeBufferPointer { inBuf in
                out.withUnsafeMutableBufferPointer { outBuf in
                    CCCryptorUpdate(ref, inBuf.baseAddress, input.count, outBuf.baseAddress, outCount, &moved)
                }
            }
        }
        var finalMoved = 0
        _ = out.withUnsafeMutableBufferPointer { outBuf in
            if let base = outBuf.baseAddress {
                CCCryptorFinal(ref, base + moved, outCount - moved, &finalMoved)
            }
        }
        return out
    }
}

enum Hashing {
    static func sha256(_ data: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBufferPointer { buf in
            _ = CC_SHA256(buf.baseAddress, CC_LONG(data.count), &out)
        }
        return out
    }

    static func hmacSHA256(key: [UInt8], message: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        key.withUnsafeBufferPointer { keyBuf in
            message.withUnsafeBufferPointer { msgBuf in
                CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA256),
                       keyBuf.baseAddress, key.count,
                       msgBuf.baseAddress, message.count,
                       &out)
            }
        }
        return out
    }
}

enum Bytes {
    static func random(count: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: count)
        let rc = SecRandomCopyBytes(kSecRandomDefault, count, &out)
        if rc != errSecSuccess {
            for i in 0..<count { out[i] = UInt8.random(in: 0...255) }
        }
        return out
    }

    static func hex(_ data: [UInt8]) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    static func fromHex(_ string: String) -> [UInt8]? {
        var s = string.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
        if s.count % 2 == 1 { s = "0" + s }
        var out: [UInt8] = []
        out.reserveCapacity(s.count / 2)
        var idx = s.startIndex
        while idx < s.endIndex {
            let next = s.index(idx, offsetBy: 2)
            guard let b = UInt8(s[idx..<next], radix: 16) else { return nil }
            out.append(b)
            idx = next
        }
        return out
    }

    static func base64(_ data: [UInt8]) -> String {
        Data(data).base64EncodedString()
    }

    static func fromBase64(_ string: String) -> [UInt8]? {
        guard let d = Data(base64Encoded: string, options: [.ignoreUnknownCharacters]) else { return nil }
        return [UInt8](d)
    }

    /// Interpret bytes as a big-endian unsigned integer string (for pins etc.)
    static func beUInt32(_ data: [UInt8]) -> UInt32 {
        var v: UInt32 = 0
        for b in data.prefix(4) { v = (v << 8) | UInt32(b) }
        return v
    }
}

extension Array where Element == UInt8 {
    func u16BE(_ offset: Int) -> UInt16 {
        UInt16(self[offset]) << 8 | UInt16(self[offset + 1])
    }
    func u32BE(_ offset: Int) -> UInt32 {
        (UInt32(self[offset]) << 24) | (UInt32(self[offset + 1]) << 16)
            | (UInt32(self[offset + 2]) << 8) | UInt32(self[offset + 3])
    }
    func u64BE(_ offset: Int) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<8 { v = v << 8 | UInt64(self[offset + i]) }
        return v
    }

    mutating func appendU16BE(_ v: UInt16) {
        append(UInt8(v >> 8)); append(UInt8(v & 0xff))
    }
    mutating func appendU32BE(_ v: UInt32) {
        append(UInt8(v >> 24)); append(UInt8((v >> 16) & 0xff))
        append(UInt8((v >> 8) & 0xff)); append(UInt8(v & 0xff))
    }
    mutating func appendU64BE(_ v: UInt64) {
        for i in (0..<8).reversed() { append(UInt8((v >> (UInt64(i) * 8)) & 0xff)) }
    }
}
