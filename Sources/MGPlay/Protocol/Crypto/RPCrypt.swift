//  RPCrypt.swift
//  MGPlay
//
//  Swift port of the PS4 Remote Play "RPCrypt" layer used by the
//  registration and control channels (AES-128-CFB with an HMAC-derived IV).
//

import Foundation

enum PS4Target: Int {
    case fwUnknown = 0
    case fwPre7   = 1  // PS4 firmware < 7.0  (RP-Version 8.0 protocol)
    case fw7      = 2  // PS4 firmware 7.x    (RP-Version 9.0 protocol)
    case fw8Plus  = 3  // PS4 firmware >= 8.0 (RP-Version 10.0 protocol)

    var isPre10: Bool { self == .fwPre7 || self == .fw7 }

    var rpVersionString: String {
        switch self {
        case .fwPre7: return "8.0"
        case .fw7: return "9.0"
        default: return "10.0"
        }
    }

    static func from(systemVersion: String) -> PS4Target {
        let v = Int(systemVersion) ?? 0
        if v >= 8000000 { return .fw8Plus }
        if v >= 7000000 { return .fw7 }
        if v > 0 { return .fwPre7 }
        return .fwUnknown
    }
}

struct RPCrypt {
    static let keySize = 0x10

    var target: PS4Target
    var bright: [UInt8]
    var ambassador: [UInt8]

    init(target: PS4Target, bright: [UInt8], ambassador: [UInt8]) {
        self.target = target
        self.bright = bright
        self.ambassador = ambassador
    }

    // MARK: - Auth init (used by the control/session channel)

    /// Derive bright + ambassador from the console nonce and the morning (RP-Key)
    /// received during registration.
    static func initAuth(target: PS4Target, nonce: [UInt8], morning: [UInt8]) -> RPCrypt {
        var bright = [UInt8](repeating: 0, count: keySize)
        var ambassador = [UInt8](repeating: 0, count: keySize)

        if target.isPre10 {
            let echoA: [UInt8] = [0x01, 0x49, 0x87, 0x9b, 0x65, 0x39, 0x8b, 0x39,
                                  0x4b, 0x3a, 0x8d, 0x48, 0xc3, 0x0a, 0xef, 0x51]
            for i in 0..<keySize {
                var v = nonce[i]
                v = v &- UInt8(i)
                v = v &- 0x27
                v ^= echoA[i]
                ambassador[i] = v
            }
            for i in 0..<keySize {
                var v = morning[i]
                v = v &- UInt8(i)
                v = v &+ 0x34
                v ^= RPCryptTables.echoB[i]
                v ^= nonce[i]
                bright[i] = v
            }
        } else {
            let keysA = RPCryptTables.keysAPs4
            let keysB = RPCryptTables.keysBPs4
            let keyAOff = Int(nonce[0] >> 3) * 0x70
            for i in 0..<keySize {
                var v = nonce[i]
                v = v &+ 0x36
                v = v &+ UInt8(i)
                v ^= keysA[keyAOff + i]
                ambassador[i] = v
            }
            let keyBOff = Int(nonce[7] >> 3) * 0x70
            for i in 0..<keySize {
                var v = keysB[keyBOff + i] ^ morning[i]
                v = v &+ 0x21
                v = v &+ UInt8(i)
                v ^= nonce[i]
                bright[i] = v
            }
        }
        return RPCrypt(target: target, bright: bright, ambassador: ambassador)
    }

    // MARK: - Regist init

    /// PS4 firmware >= 8.0 registration crypt.
    static func initRegist(target: PS4Target, ambassador: [UInt8], key0Off: Int, pin: UInt32) -> RPCrypt {
        precondition(key0Off < 0x20)
        var bright = [UInt8](repeating: 0, count: keySize)
        for i in 0..<keySize {
            bright[i] = RPCryptTables.ps4Keys0[i * 0x20 + key0Off]
        }
        bright[0xc] ^= UInt8((pin >> 0x18) & 0xff)
        bright[0xd] ^= UInt8((pin >> 0x10) & 0xff)
        bright[0xe] ^= UInt8((pin >> 0x08) & 0xff)
        bright[0xf] ^= UInt8(pin & 0xff)
        return RPCrypt(target: target, bright: bright, ambassador: ambassador)
    }

    /// PS4 firmware < 8.0 registration crypt.
    static func initRegistPre10(ambassador: [UInt8], pin: UInt32) -> RPCrypt {
        var bright = RPCryptTables.registAESKey
        bright[0] ^= UInt8((pin >> 0x18) & 0xff)
        bright[1] ^= UInt8((pin >> 0x10) & 0xff)
        bright[2] ^= UInt8((pin >> 0x08) & 0xff)
        bright[3] ^= UInt8(pin & 0xff)
        return RPCrypt(target: .fw7, bright: bright, ambassador: ambassador)
    }

    // MARK: - Aeropause (registration handshake blobs)

    static func aeropause(target: PS4Target, key1Off: Int, ambassador: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: keySize)
        let keys1 = RPCryptTables.ps4Keys1
        for i in 0..<keySize {
            let k = keys1[i * 0x20 + key1Off]
            out[i] = (ambassador[i] ^ k) &+ 0x29 &+ UInt8(i)
        }
        return out
    }

    static func aeropausePre10(ambassador: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: keySize)
        for i in 0..<keySize {
            var v = ambassador[i]
            v = v &- UInt8(i)
            v = v &- 0x29
            v ^= RPCryptTables.echoB[i]
            out[i] = v
        }
        return out
    }

    // MARK: - Encrypt / decrypt

    private func hmacKey() -> [UInt8] {
        switch target {
        case .fwPre7, .fw7: return RPCryptTables.hmacKeyPs4Pre10
        default: return RPCryptTables.hmacKeyPs4
        }
    }

    func generateIV(counter: UInt64) -> [UInt8] {
        var msg = ambassador
        msg.appendU64BE(counter)
        let hmac = Hashing.hmacSHA256(key: hmacKey(), message: msg)
        return Array(hmac[0..<RPCrypt.keySize])
    }

    func crypt(counter: UInt64, _ input: [UInt8], encrypt: Bool) -> [UInt8] {
        let iv = generateIV(counter: counter)
        return AES128.cfb128(key: bright, iv: iv, encrypt: encrypt, input)
    }

    func encrypt(counter: UInt64, _ input: [UInt8]) -> [UInt8] {
        crypt(counter: counter, input, encrypt: true)
    }

    func decrypt(counter: UInt64, _ input: [UInt8]) -> [UInt8] {
        crypt(counter: counter, input, encrypt: false)
    }
}
