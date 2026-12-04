//  GKCrypt.swift
//  MGPlay
//
//  Session key stream + AES-GCM MAC (GMAC) with key evolution,
//  matching the Takion "gkcrypt" construction exactly.
//

import Foundation
import CommonCrypto
import CryptoKit

final class GKCrypt {
    let index: UInt8
    private let keyBase: [UInt8]
    private let iv: [UInt8]
    private let ecdhSecret: [UInt8]

    // GMAC key evolution (refresh every 45000 key bytes)
    private var keyGmacBase: [UInt8]
    private var keyGmacCurrent: [UInt8]
    private var keyGmacIndexCurrent: UInt64 = 0

    init?(handshakeKey: [UInt8], ecdhSecret: [UInt8], index: UInt8) {
        self.index = index
        self.ecdhSecret = ecdhSecret

        // data = { 1, index, 0 } + handshake_key(16) + { 1, 0 }
        var data = Data([1, index, 0])
        data.append(contentsOf: handshakeKey)
        data.append(contentsOf: [1, 0])
        let hmac = CryptoSupport.hmacSHA256(key: Data(ecdhSecret), message: data)
        guard hmac.count == 32 else { return nil }
        self.keyBase = [UInt8](hmac.prefix(16))
        self.iv = [UInt8](hmac.suffix(16))

        self.keyGmacBase = GKCrypt.genGmacKey(index: 0, keyBase: keyBase, iv: self.iv)
        self.keyGmacCurrent = self.keyGmacBase
    }

    // MARK: - Counter add (little-endian byte-wise with carry)

    static func counterAdd(_ base: [UInt8], _ v: UInt64) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        var carry = v
        var i = 0
        repeat {
            let r = UInt64(base[i]) + carry
            out[i] = UInt8(truncatingIfNeeded: r & 0xff)
            carry = r >> 8
            i += 1
        } while i < 16 && carry != 0
        if i < 16 {
            out[i...] = base[i...]
        }
        return out
    }

    // MARK: - GMAC key generation

    /// key_out = fold(SHA256(key_base || counterAdd(iv, index * 44910)))
    static func genGmacKey(index: UInt64, keyBase: [UInt8], iv: [UInt8]) -> [UInt8] {
        var data = Data(keyBase)
        data.append(contentsOf: counterAdd(iv, index &* 44910))
        let md = CryptoSupport.sha256(data)
        var first = [UInt8](md.prefix(16))
        let second = [UInt8](md.suffix(16))
        for i in 0..<16 {
            first[i] ^= second[i]
        }
        return first
    }

    private func gmacKey(for keyPos: UInt64) -> [UInt8] {
        let keyIndex = (keyPos > 0 ? keyPos - 1 : 0) / 45000
        if keyIndex > keyGmacIndexCurrent {
            keyGmacCurrent = GKCrypt.genGmacKey(index: keyIndex, keyBase: keyGmacBase, iv: iv)
            keyGmacIndexCurrent = keyIndex
            return keyGmacCurrent
        } else if keyIndex < keyGmacIndexCurrent {
            if keyIndex == 0 { return keyGmacBase }
            return GKCrypt.genGmacKey(index: keyIndex, keyBase: keyGmacBase, iv: iv)
        }
        return keyGmacCurrent
    }

    // MARK: - GMAC

    /// AES-128-GCM tag (truncated to 4 bytes) of `data` with the gmac key for keyPos.
    func gmac(keyPos: UInt64, data: Data) -> Data {
        let nonceBytes = GKCrypt.counterAdd(iv, keyPos / 0x10)
        let key = SymmetricKey(data: Data(gmacKey(for: keyPos)))
        let nonce: AES.GCM.Nonce
        do {
            nonce = try AES.GCM.Nonce(data: Data(nonceBytes))
        } catch {
            return Data([0, 0, 0, 0])
        }
        guard let sealed = try? AES.GCM.seal(data, using: key, nonce: nonce) else {
            return Data([0, 0, 0, 0])
        }
        return sealed.tag.prefix(4)
    }

    // MARK: - Keystream / encrypt / decrypt

    /// AES-ECB(keyBase) over counter blocks starting at keyPos (aligned).
    private func genKeyStream(keyPos: UInt64, count: Int) -> Data {
        var out = Data(count: count)
        let counterOffset = keyPos / 16
        for block in 0..<(count / 16) {
            let counter = GKCrypt.counterAdd(iv, counterOffset + UInt64(block))
            var blockOut = [UInt8](repeating: 0, count: 16)
            var outLen = 0
            CCCrypt(CCOperation(kCCEncrypt),
                    CCAlgorithm(kCCAlgorithmAES128),
                    CCOptions(kCCOptionECBMode),
                    keyBase, 16, nil,
                    counter, 16,
                    &blockOut, 16, &outLen)
            out.replaceSubrange(block*16..<(block+16), with: blockOut)
        }
        return out
    }

    /// Encrypt/decrypt in place (XOR with key stream at keyPos).
    func applyKeyStream(keyPos: UInt64, data: inout Data) {
        guard !data.isEmpty else { return }
        let paddingPre = Int(keyPos % 16)
        let fullSize = ((paddingPre + data.count + 15) / 16) * 16
        let keyStream = genKeyStream(keyPos: keyPos - UInt64(paddingPre), count: fullSize)
        for i in 0..<data.count {
            data[i] ^= keyStream[paddingPre + i]
        }
    }
}
