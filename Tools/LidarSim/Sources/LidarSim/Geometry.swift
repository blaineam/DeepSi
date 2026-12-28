// Signed-distance shapes for the simulated scans. Metres, y up, camera looks along +z.
import Foundation

typealias V3 = SIMD3<Double>

@inline(__always) func dot(_ a: V3, _ b: V3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
@inline(__always) func length(_ a: V3) -> Double { dot(a, a).squareRoot() }
@inline(__always) func normalize(_ a: V3) -> V3 { a / length(a) }
@inline(__always) func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

/// Polynomial smooth minimum: joins body parts without a crease.
@inline(__always) func blend(_ a: Double, _ b: Double, _ k: Double) -> Double {
    let h = max(k - abs(a - b), 0) / k
    return min(a, b) - h * h * k * 0.25
}

@inline(__always) func sphere(_ p: V3, _ c: V3, _ r: Double) -> Double { length(p - c) - r }

/// Tapered limb from `a` (radius ra) to `b` (radius rb).
@inline(__always) func limb(_ p: V3, _ a: V3, _ b: V3, _ ra: Double, _ rb: Double) -> Double {
    let ab = b - a, ap = p - a
    let t = min(max(dot(ap, ab) / dot(ab, ab), 0), 1)
    return length(ap - ab * t) - mix(ra, rb, t)
}

@inline(__always) func ellipsoid(_ p: V3, _ c: V3, _ r: V3) -> Double {
    let q = p - c
    let k0 = length(q / r), k1 = length(q / (r * r))
    return k1 < 1e-9 ? -min(r.x, min(r.y, r.z)) : k0 * (k0 - 1) / k1
}

@inline(__always) func roundBox(_ p: V3, _ c: V3, _ half: V3, _ r: Double) -> Double {
    let s = p - c
    let q = V3(abs(s.x), abs(s.y), abs(s.z)) - half + V3(repeating: r)
    let out = V3(max(q.x, 0), max(q.y, 0), max(q.z, 0))
    return length(out) + min(max(q.x, max(q.y, q.z)), 0) - r
}

/// Upright cone frustum / cylinder.
@inline(__always) func cone(_ p: V3, _ base: V3, _ h: Double, _ r0: Double, _ r1: Double) -> Double {
    let q = p - base
    let t = min(max(q.y / h, 0), 1)
    let side = ((q.x * q.x + q.z * q.z).squareRoot() - mix(r0, r1, t)) * 0.85
    return max(side, max(-q.y, q.y - h))
}

@inline(__always) func rotY(_ p: V3, _ a: Double) -> V3 {
    let c = cos(a), s = sin(a)
    return V3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z)
}
@inline(__always) func rotX(_ p: V3, _ a: Double) -> V3 {
    let c = cos(a), s = sin(a)
    return V3(p.x, c * p.y - s * p.z, s * p.y + c * p.z)
}
@inline(__always) func rotZ(_ p: V3, _ a: Double) -> V3 {
    let c = cos(a), s = sin(a)
    return V3(c * p.x - s * p.y, s * p.x + c * p.y, p.z)
}

/// Smooth value noise, 0...1, seeded so every run draws the same scan.
struct Noise {
    let seed: UInt64
    private func hash(_ x: Int, _ y: Int, _ z: Int) -> Double {
        var h = UInt64(bitPattern: Int64(x &* 73_856_093 ^ y &* 19_349_663 ^ z &* 83_492_791)) &+ seed
        h ^= h >> 33; h = h &* 0xff51afd7ed558ccd; h ^= h >> 33; h = h &* 0xc4ceb9fe1a85ec53; h ^= h >> 33
        return Double(h >> 11) / Double(UInt64(1) << 53)
    }
    func callAsFunction(_ x: Double, _ y: Double, _ z: Double = 0) -> Double {
        let fx = floor(x), fy = floor(y), fz = floor(z)
        func s(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        let tx = s(x - fx), ty = s(y - fy), tz = s(z - fz)
        let i = Int(fx), j = Int(fy), k = Int(fz)
        func row(_ j: Int, _ k: Int) -> Double { mix(hash(i, j, k), hash(i + 1, j, k), tx) }
        return mix(mix(row(j, k), row(j + 1, k), ty), mix(row(j, k + 1), row(j + 1, k + 1), ty), tz)
    }
}
