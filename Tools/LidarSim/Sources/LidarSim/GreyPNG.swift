// A grey 8-bit PNG without any image library, so the tool builds anywhere Swift does.
import Foundation

enum GreyPNG {
    static func encode(_ pixels: [UInt8], width: Int, height: Int) -> Data {
        var rows: [UInt8] = []
        rows.reserveCapacity((width + 1) * height)
        for y in 0..<height {
            rows.append(0)
            rows.append(contentsOf: pixels[(y * width)..<((y + 1) * width)])
        }
        var zlib: [UInt8] = [0x78, 0x01]
        var start = 0
        while start < rows.count {
            let n = min(65_535, rows.count - start)
            zlib.append(start + n == rows.count ? 1 : 0)
            zlib.append(contentsOf: [UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8((~n >> 8) & 255)])
            zlib.append(contentsOf: rows[start..<(start + n)])
            start += n
        }
        zlib.append(contentsOf: big(adler(rows)))
        var png = Data([137, 80, 78, 71, 13, 10, 26, 10])
        png.append(chunk("IHDR", big(UInt32(width)) + big(UInt32(height)) + [8, 0, 0, 0, 0]))
        png.append(chunk("IDAT", zlib))
        png.append(chunk("IEND", []))
        return png
    }

    private static func big(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)] }

    private static func chunk(_ type: String, _ body: [UInt8]) -> Data {
        let tagged = Array(type.utf8) + body
        return Data(big(UInt32(body.count)) + tagged + big(crc(tagged)))
    }

    private static func adler(_ bytes: [UInt8]) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        for v in bytes { a = (a + UInt32(v)) % 65_521; b = (b + a) % 65_521 }
        return b << 16 | a
    }

    private static let table: [UInt32] = (0..<256).map { n in
        (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }
    private static func crc(_ bytes: [UInt8]) -> UInt32 {
        ~bytes.reduce(UInt32.max) { table[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) }
    }
}
