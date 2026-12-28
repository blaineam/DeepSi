//
//  ScanPreview.swift
//  Deepsi
//
//  Small depth scans that ship with the app, colored in any look: the looks
//  picker, the pack cards and the gallery's empty state show real results
//  before a camera has seen anything. The scans are simulated
//  (Tools/LidarSim): 240 x 320, the size and texture an iPhone streams.
//

import SwiftUI
import CoreImage
import ImageIO

enum SampleScan: String, CaseIterable {
    case dog, wave, room, camp

    static let width = 240, height = 320

    private static let cache = NSCache<NSString, NSData>()

    /// One byte per pixel, white is near. Empty if the file is missing.
    var pixels: [UInt8] {
        if let cached = Self.cache.object(forKey: rawValue as NSString) { return [UInt8](cached as Data) }
        guard let url = Bundle.main.url(forResource: "scan-\(rawValue)", withExtension: "png"),
              let read = Self.greyPixels(ofPNGAt: url) else { return [] }
        Self.cache.setObject(Data(read) as NSData, forKey: rawValue as NSString)
        return read
    }

    /// Reads a grey PNG without any color matching, so the values stay depth.
    static func greyPixels(ofPNGAt url: URL) -> [UInt8]? {
        let grey = CGColorSpaceCreateDeviceGray()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let image = decoded.copy(colorSpace: grey) ?? Optional(decoded) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: grey, bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? bytes : nil
    }

    /// The scan as the disparity image the live pipeline colors.
    static func disparity(_ pixels: [UInt8]) -> CIImage? {
        guard pixels.count == width * height else { return nil }
        return CIImage(bitmapData: Data(pixels), bytesPerRow: width, size: CGSize(width: width, height: height),
                       format: .L8, colorSpace: nil)
    }
}

enum ScanPainter {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    @MainActor
    static func image(_ scan: SampleScan, _ look: DepthLook, _ traits: UITraitCollection) -> UIImage? {
        let ramp = look.ramp(for: traits)
        var hasher = Hasher()
        hasher.combine(ramp)
        let key = "\(scan.rawValue).\(hasher.finalize())" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let pixels = scan.pixels
        guard !pixels.isEmpty, let painted = image(rgba: ramp.paint(pixels), width: SampleScan.width, height: SampleScan.height) else { return nil }
        let image = UIImage(cgImage: painted)
        cache.setObject(image, forKey: key)
        return image
    }

    static func image(rgba: [UInt8], width: Int, height: Int) -> CGImage? {
        guard rgba.count == width * height * 4, let provider = CGDataProvider(data: Data(rgba) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// The ramp as the one-row picture CIColorMap reads.
    static func lookupTable(_ ramp: ColorRamp) -> CIImage? {
        image(rgba: ramp.table(count: 256), width: 256, height: 1).map { CIImage(cgImage: $0) }
    }
}

/// One scan in one look, filling whatever frame it is given.
struct ScanPreview: View {
    let scan: SampleScan
    let look: DepthLook
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // The empty color takes the proposed size; the picture only covers it, so a tile is never bigger to a
        // finger than it looks.
        Color.black
            .overlay {
                if let image = ScanPainter.image(scan, look, UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)) {
                    Image(uiImage: image).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

/// A scan that fades slowly through several looks. Holds still with Reduce Motion.
struct ScanSlideshow: View {
    let scan: SampleScan
    let looks: [DepthLook]
    var seconds = 2.2
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ScanPreview(scan: scan, look: looks[index % looks.count])
                .id(index)
                .transition(.opacity)
        }
        .clipped()
        .task(id: reduceMotion) {
            guard looks.count > 1, !reduceMotion, !ScreenshotMode.isActive else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.8)) { index = (index + 1) % looks.count }
            }
        }
    }
}
