//
//  ColorRamp.swift
//  Deepsi
//
//  How a depth value becomes a color. Pure arithmetic with no UIKit, so the
//  ramps are tested without a device and the same code draws the live view's
//  lookup table, the looks picker, the pack cards and the store pictures.
//

import Foundation

/// A color in sRGB, 0...1 per channel.
struct RGB: Hashable, Codable {
    var red: Double, green: Double, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        func clean(_ v: Double) -> Double { v.isFinite ? min(max(v, 0), 1) : 0 }
        self.red = clean(red); self.green = clean(green); self.blue = clean(blue)
    }

    init(hex: UInt32) {
        self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255)
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try box.decode(Double.self, forKey: .red), try box.decode(Double.self, forKey: .green),
                  try box.decode(Double.self, forKey: .blue))
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    /// Perceived lightness, 0 (black) ... 1 (white).
    var lightness: Double { Oklab(self).l }

    static let black = RGB(0, 0, 0)
    static let white = RGB(1, 1, 1)
}

/// Oklab: a color space in which halfway between two colors LOOKS halfway. Mixing plain sRGB instead sends
/// blue-to-orange through a dull brown-gray, which is exactly what a dual tone must not do.
struct Oklab {
    var l: Double, a: Double, b: Double

    init(l: Double, a: Double, b: Double) { self.l = l; self.a = a; self.b = b }

    init(_ c: RGB) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(c.red), g = linear(c.green), b = linear(c.blue)
        let x = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let y = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let z = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        self.init(l: 0.2104542553 * x + 0.7936177850 * y - 0.0040720468 * z,
                  a: 1.9779984951 * x - 2.4285922050 * y + 0.4505937099 * z,
                  b: 0.0259040371 * x + 0.7827717662 * y - 0.8086757660 * z)
    }

    var rgb: RGB {
        func gamma(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        return RGB(gamma(4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z),
                   gamma(-1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z),
                   gamma(-0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z))
    }

    var chroma: Double { (a * a + b * b).squareRoot() }
}

/// Colors along depth: position 0 is the farthest thing the sensor sees, 1 is about a metre away or nearer.
struct ColorRamp: Hashable {
    struct Stop: Hashable {
        var at: Double
        var color: RGB
    }

    enum Mix: Hashable {
        /// Straight sRGB, as the original single-color themes have always mixed.
        case plain
        /// Perceptual, kept vivid between two strong colors.
        case vivid
    }

    let stops: [Stop]
    let mix: Mix
    /// Which depths the ramp runs over. Depth arrives as 1 / distance: 0.125 is eight metres, 0.3 the far wall of a
    /// room, 0.8 someone at arm's length and a bit, 1 a metre or nearer.
    let range: ClosedRange<Double>
    /// Below 1, distant things get more of the ramp.
    let spread: Double

    init(stops: [Stop], mix: Mix = .vivid, range: ClosedRange<Double> = 0...1, spread: Double = 1) {
        self.stops = stops.sorted { $0.at < $1.at }
        self.mix = mix
        self.range = range
        self.spread = spread
    }

    /// Evenly spaced colors, far to near.
    init(_ hexes: [UInt32], range: ClosedRange<Double>, spread: Double) {
        let last = Double(max(hexes.count - 1, 1))
        self.init(stops: hexes.enumerated().map { Stop(at: Double($0.offset) / last, color: RGB(hex: $0.element)) },
                  range: range, spread: spread)
    }

    func color(at disparity: Double) -> RGB {
        guard let first = stops.first, let last = stops.last else { return .black }
        let value = disparity.isFinite ? disparity : 0
        let clamped = min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        let t = spread == 1 ? clamped : pow(clamped, spread)
        if t <= first.at { return first.color }
        if t >= last.at { return last.color }
        let upper = stops.firstIndex { $0.at >= t } ?? stops.count - 1
        let lo = stops[upper - 1], hi = stops[upper]
        let width = hi.at - lo.at
        guard width > 0 else { return hi.color }
        return Self.blend(lo.color, hi.color, (t - lo.at) / width, mix)
    }

    static func blend(_ from: RGB, _ to: RGB, _ t: Double, _ mix: Mix) -> RGB {
        switch mix {
        case .plain:
            return RGB(from.red + (to.red - from.red) * t, from.green + (to.green - from.green) * t, from.blue + (to.blue - from.blue) * t)
        case .vivid:
            let p = Oklab(from), q = Oklab(to)
            var m = Oklab(l: p.l + (q.l - p.l) * t, a: p.a + (q.a - p.a) * t, b: p.b + (q.b - p.b) * t)
            // Two opposite hues still cancel to gray in the middle: give back most of the color they lost.
            let wanted = (p.chroma + (q.chroma - p.chroma) * t) * 0.94
            if m.chroma > 0.004, m.chroma < wanted {
                let lift = min(wanted / m.chroma, 2.6)
                m.a *= lift; m.b *= lift
            }
            return m.rgb
        }
    }

    /// `count` RGBA pixels, far to near: the lookup table the live view maps every frame through.
    func table(count: Int = 256) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(count * 4)
        for i in 0..<count {
            let c = color(at: Double(i) / Double(max(count - 1, 1)))
            out.append(UInt8((c.red * 255).rounded()))
            out.append(UInt8((c.green * 255).rounded()))
            out.append(UInt8((c.blue * 255).rounded()))
            out.append(255)
        }
        return out
    }

    /// Colors an 8-bit scan (white is near). Used for still previews; the live view uses the GPU.
    func paint(_ scan: [UInt8]) -> [UInt8] {
        let lookup = table()
        var out = [UInt8](repeating: 255, count: scan.count * 4)
        for (i, value) in scan.enumerated() {
            let k = Int(value) * 4
            out[i * 4] = lookup[k]; out[i * 4 + 1] = lookup[k + 1]; out[i * 4 + 2] = lookup[k + 2]
        }
        return out
    }
}
