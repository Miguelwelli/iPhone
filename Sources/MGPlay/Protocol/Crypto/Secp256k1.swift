//  Secp256k1.swift
//  MGPlay
//
//  Minimal, dependency-free secp256k1 (ECDH) implementation.
//  The PS4 Remote Play session handshake derives its stream keys from an
//  ECDH exchange over secp256k1 (uncompressed SEC1 points + HMAC-SHA256 sig).
//

import Foundation

/// Unsigned 256-bit integer, 4 limbs, little-endian (limb 0 = least significant).
struct U256 {
    var limbs: (UInt64, UInt64, UInt64, UInt64)

    static let zero = U256(limbs: (0, 0, 0, 0))
    static let one = U256(limbs: (1, 0, 0, 0))

    init(limbs: (UInt64, UInt64, UInt64, UInt64)) {
        self.limbs = limbs
    }

    init(bigEndian data: [UInt8]) {
        precondition(data.count <= 32)
        var padded = [UInt8](repeating: 0, count: 32 - data.count) + data
        func limb(_ offset: Int) -> UInt64 {
            var v: UInt64 = 0
            for i in 0..<8 { v = v << 8 | UInt64(padded[offset + i]) }
            return v
        }
        // data is big-endian: most significant at index 0
        limbs = (limb(24), limb(16), limb(8), limb(0))
        padded.removeAll()
    }

    init(_ value: UInt64) {
        limbs = (value, 0, 0, 0)
    }

    var bigEndian: [UInt8] {
        var out = [UInt8](repeating: 0, count: 32)
        for i in 0..<8 {
            out[i] = UInt8((limbs.3 >> (56 - UInt64(i) * 8)) & 0xff)
            out[8 + i] = UInt8((limbs.2 >> (56 - UInt64(i) * 8)) & 0xff)
            out[16 + i] = UInt8((limbs.1 >> (56 - UInt64(i) * 8)) & 0xff)
            out[24 + i] = UInt8((limbs.0 >> (56 - UInt64(i) * 8)) & 0xff)
        }
        return out
    }

    var isZero: Bool { limbs.0 == 0 && limbs.1 == 0 && limbs.2 == 0 && limbs.3 == 0 }

    func bit(_ i: Int) -> Bool {
        let limb: UInt64
        switch i / 64 {
        case 0: limb = limbs.0
        case 1: limb = limbs.1
        case 2: limb = limbs.2
        default: limb = limbs.3
        }
        return (limb >> UInt64(i % 64)) & 1 == 1
    }

    static func < (a: U256, b: U256) -> Bool {
        if a.limbs.3 != b.limbs.3 { return a.limbs.3 < b.limbs.3 }
        if a.limbs.2 != b.limbs.2 { return a.limbs.2 < b.limbs.2 }
        if a.limbs.1 != b.limbs.1 { return a.limbs.1 < b.limbs.1 }
        return a.limbs.0 < b.limbs.0
    }

    static func == (a: U256, b: U256) -> Bool {
        a.limbs.0 == b.limbs.0 && a.limbs.1 == b.limbs.1
            && a.limbs.2 == b.limbs.2 && a.limbs.3 == b.limbs.3
    }

    /// Wrapping add.
    static func &+ (a: U256, b: U256) -> U256 {
        var r: [UInt64] = [0, 0, 0, 0]
        let av = [a.limbs.0, a.limbs.1, a.limbs.2, a.limbs.3]
        let bv = [b.limbs.0, b.limbs.1, b.limbs.2, b.limbs.3]
        var carry: UInt64 = 0
        for i in 0..<4 {
            let (s1, o1) = av[i].addingReportingOverflow(bv[i])
            let (s2, o2) = s1.addingReportingOverflow(carry)
            r[i] = s2
            carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        return U256(limbs: (r[0], r[1], r[2], r[3]))
    }

    /// Wrapping sub.
    static func &- (a: U256, b: U256) -> U256 {
        var r: [UInt64] = [0, 0, 0, 0]
        let av = [a.limbs.0, a.limbs.1, a.limbs.2, a.limbs.3]
        let bv = [b.limbs.0, b.limbs.1, b.limbs.2, b.limbs.3]
        var borrow: UInt64 = 0
        for i in 0..<4 {
            let (d1, u1) = av[i].subtractingReportingOverflow(bv[i])
            let (d2, u2) = d1.subtractingReportingOverflow(borrow)
            r[i] = d2
            borrow = (u1 ? 1 : 0) + (u2 ? 1 : 0)
        }
        return U256(limbs: (r[0], r[1], r[2], r[3]))
    }

    /// 256x256 -> 512-bit product as (low, high).
    static func mulWide(_ a: U256, _ b: U256) -> (low: U256, high: U256) {
        let av = [a.limbs.0, a.limbs.1, a.limbs.2, a.limbs.3]
        let bv = [b.limbs.0, b.limbs.1, b.limbs.2, b.limbs.3]
        var r = [UInt64](repeating: 0, count: 8)
        for i in 0..<4 {
            var carry: UInt64 = 0
            for j in 0..<4 {
                let (hi, lo) = av[i].multipliedFullWidth(by: bv[j])
                var (s, o) = r[i + j].addingReportingOverflow(lo)
                let (s2, o2) = s.addingReportingOverflow(carry)
                r[i + j] = s2
                // carry for next position: hi + overflow bits
                var (c, o3) = hi.addingReportingOverflow(o ? 1 : 0)
                let (c2, o4) = c.addingReportingOverflow(o2 ? 1 : 0)
                carry = c2 + (o3 ? 1 : 0) + (o4 ? 1 : 0)
            }
            r[i + 4] = r[i + 4] &+ carry
        }
        return (U256(limbs: (r[0], r[1], r[2], r[3])),
                U256(limbs: (r[4], r[5], r[6], r[7])))
    }
}

/// Field arithmetic and point operations for secp256k1.
enum Secp256k1 {
    /// p = 2^256 - 2^32 - 977
    static let p = U256(limbs: (0xfffffffefffffc2f, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff))
    /// Curve order n
    static let n = U256(limbs: (0xbfd25e8cd0364141, 0xbaaedce6af48a03b, 0xfffffffffffffffe, 0xffffffffffffffff))

    // MARK: - Field mod p

    /// Reduce a 512-bit value mod p using 2^256 ≡ 0x1000003D1 (mod p).
    static func reduce(_ low: U256, _ high: U256) -> U256 {
        // acc = low + high * 0x1000003D1
        let factor = U256(limbs: (0x1000003d1, 0, 0, 0))
        let (hLow, hHigh) = U256.mulWide(high, factor)
        var acc = U256.zero
        var carry: UInt64 = 0
        let av = [low.limbs.0, low.limbs.1, low.limbs.2, low.limbs.3]
        let bv = [hLow.limbs.0, hLow.limbs.1, hLow.limbs.2, hLow.limbs.3]
        var r = [UInt64](repeating: 0, count: 4)
        for i in 0..<4 {
            let (s1, o1) = av[i].addingReportingOverflow(bv[i])
            let (s2, o2) = s1.addingReportingOverflow(carry)
            r[i] = s2
            carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        acc = U256(limbs: (r[0], r[1], r[2], r[3]))

        // Fold hHigh * 0x1000003D1 into acc (hHigh is small after first fold).
        if !hHigh.isZero {
            let (hLow2, hHigh2) = U256.mulWide(hHigh, factor)
            acc = acc &+ hLow2
            if !hHigh2.isZero {
                let (hLow3, _) = U256.mulWide(hHigh2, factor)
                acc = acc &+ hLow3
            }
        }
        // carry out of the 256-bit sum can be folded too (rare)
        if carry != 0 {
            acc = acc &+ U256(limbs: (carry &* 0x1000003d1, carry >> 31, 0, 0))
        }
        while !(acc < p) {
            acc = acc &- p
        }
        return acc
    }

    static func add(_ a: U256, _ b: U256) -> U256 {
        var s = a &+ b
        // handle overflow past 2^256
        let av = [a.limbs.0, a.limbs.1, a.limbs.2, a.limbs.3]
        let bv = [b.limbs.0, b.limbs.1, b.limbs.2, b.limbs.3]
        var carry: UInt64 = 0
        for i in 0..<4 {
            let (s1, o1) = av[i].addingReportingOverflow(bv[i])
            let (s2, o2) = s1.addingReportingOverflow(carry)
            _ = s2
            carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        if carry != 0 {
            s = s &- p // 2^256 ≡ 0 mod p? No: s wrapped; s_wrapped = a+b-2^256 → true value = s_wrapped + 2^256 ≡ s_wrapped + 0x1000003D1
            s = s &+ U256(limbs: (0x1000003d1, 0, 0, 0))
        }
        while !(s < p) { s = s &- p }
        return s
    }

    static func sub(_ a: U256, _ b: U256) -> U256 {
        if !(a < b) { return a &- b }
        return p &- (b &- a)
    }

    static func mul(_ a: U256, _ b: U256) -> U256 {
        let (lo, hi) = U256.mulWide(a, b)
        return reduce(lo, hi)
    }

    static func square(_ a: U256) -> U256 { mul(a, a) }

    /// Modular inverse mod p via Fermat (a^(p-2)).
    static func inverse(_ a: U256) -> U256 {
        // exponent p-2
        var e = p &- U256(limbs: (2, 0, 0, 0))
        var result = U256.one
        var base = a
        for i in 0..<256 {
            if e.bit(i) { result = mul(result, base) }
            base = square(base)
        }
        return result
    }

    // MARK: - Jacobian points

    struct Point {
        var x: U256
        var y: U256
        var z: U256
        static let infinity = Point(x: .one, y: .one, z: .zero)
        var isInfinity: Bool { z.isZero }
    }

    static func toAffine(_ p: Point) -> (x: U256, y: U256)? {
        guard !p.isInfinity else { return nil }
        let zInv = inverse(p.z)
        let zInv2 = square(zInv)
        let zInv3 = mul(zInv2, zInv)
        return (mul(p.x, zInv2), mul(p.y, zInv3))
    }

    static func double(_ p: Point) -> Point {
        if p.isInfinity || p.y.isZero { return .infinity }
        let a = square(p.x)               // X1²
        let b = square(p.y)               // Y1²
        let c = square(b)                 // B²
        // D = 2*((X1+B)² - A - C)
        var d = square(add(p.x, b))
        d = sub(d, a)
        d = sub(d, c)
        d = add(d, d)
        let e = add(add(a, a), a)         // 3*A (a = 0)
        let f = square(e)
        let x3 = sub(f, add(d, d))
        var y3 = mul(e, sub(d, x3))
        let eightC = mul(c, U256(limbs: (8, 0, 0, 0)))
        y3 = sub(y3, eightC)
        let z3 = mul(add(p.y, p.y), p.z)
        return Point(x: x3, y: y3, z: z3)
    }

    static func add(_ p: Point, _ q: Point) -> Point {
        if p.isInfinity { return q }
        if q.isInfinity { return p }
        let z1z1 = square(p.z)
        let z2z2 = square(q.z)
        let u1 = mul(p.x, z2z2)
        let u2 = mul(q.x, z1z1)
        let s1 = mul(mul(p.y, q.z), z2z2)
        let s2 = mul(mul(q.y, p.z), z1z1)
        if u1 == u2 {
            if s1 == s2 { return double(p) }
            return .infinity
        }
        let h = sub(u2, u1)
        let r = sub(s2, s1)
        let h2 = square(h)
        let h3 = mul(h2, h)
        let u1h2 = mul(u1, h2)
        let x3 = sub(sub(square(r), h3), add(u1h2, u1h2))
        let y3 = sub(mul(r, sub(u1h2, x3)), mul(s1, h3))
        let z3 = mul(mul(p.z, q.z), h)
        return Point(x: x3, y: y3, z: z3)
    }

    /// Scalar multiplication (double-and-add, MSB first).
    static func multiply(_ scalar: U256, _ point: Point) -> Point {
        var result = Point.infinity
        var addend = point
        for i in (0..<256).reversed() {
            result = double(result)
            if scalar.bit(i) {
                result = add(result, addend)
            }
        }
        return result
    }

    static let generator = Point(
        x: U256(limbs: (0x59f2815b16f81798, 0x0296a427342ae6d0, 0xb85148673dd5b14d, 0x79be667ef9dcbbac)),
        y: U256(limbs: (0x9c47d08ffb10d4b8, 0xfd17b448a6855419, 0x5da4fbfc0e1108a8, 0x483ada7726a3c465)),
        z: .one)

    // MARK: - ECDH API

    struct KeyPair {
        let privateKey: [UInt8] // 32 bytes BE
        let publicKey: [UInt8]  // 65 bytes SEC1 uncompressed (0x04 || X || Y)
    }

    static func generateKeyPair() -> KeyPair {
        var priv: U256
        repeat {
            priv = U256(bigEndian: Bytes.random(count: 32))
        } while priv.isZero || !(priv < n)
        return keyPair(privateKey: priv)
    }

    static func keyPair(privateKey: U256) -> KeyPair {
        let point = multiply(privateKey, generator)
        guard let (x, y) = toAffine(point) else {
            fatalError("invalid secp256k1 point")
        }
        return KeyPair(privateKey: privateKey.bigEndian,
                       publicKey: [0x04] + x.bigEndian + y.bigEndian)
    }

    /// Derive the shared secret (X coordinate, 32 bytes) from our private key
    /// and the remote's uncompressed public key.
    static func sharedSecret(privateKey: [UInt8], remotePublicKey: [UInt8]) -> [UInt8]? {
        guard remotePublicKey.count == 65, remotePublicKey[0] == 0x04 else { return nil }
        let x = U256(bigEndian: Array(remotePublicKey[1..<33]))
        let y = U256(bigEndian: Array(remotePublicKey[33..<65]))
        let remote = Point(x: x, y: y, z: .one)
        let priv = U256(bigEndian: privateKey)
        let shared = multiply(priv, remote)
        guard let (sx, _) = toAffine(shared) else { return nil }
        return sx.bigEndian
    }
}
