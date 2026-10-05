//
//  DepthPipelineTests.swift
//  DeepsiTests
//
//  The live depth colorize core without camera hardware: float16 <-> 32
//  vImage conversion, front-camera disparity normalization, and
//  AVDepthData.depthMapTransformedImage over a synthetic disparity map
//  (AVDepthData(fromDictionaryRepresentation:)).
//

import XCTest
import AVFoundation
import ImageIO
@testable import Deepsi

final class DepthPipelineTests: XCTestCase {

    // MARK: - Helpers

    /// IEEE half bit patterns, independent of the code under test.
    private let halfBits: [(Float, UInt16)] = [
        (0, 0x0000), (0.5, 0x3800), (1, 0x3C00), (-2, 0xC000), (65504, 0x7BFF),
    ]

    private func halfs(_ values: [Float]) -> [UInt16] {
        values.map { Swift.Float16($0).bitPattern }
    }

    private func floats(_ bits: [UInt16]) -> [Float] {
        bits.map { Float(Swift.Float16(bitPattern: $0)) }
    }

    /// A DisparityFloat16 pixel buffer holding `values` row-major.
    private func disparityBuffer(width: Int, height: Int, values: [Float]) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_DisparityFloat16, nil, &buffer)
        XCTAssertEqual(status, kCVReturnSuccess)
        let pb = try XCTUnwrap(buffer)
        XCTAssertEqual(CVPixelBufferGetBytesPerRow(pb), width * 2,
                       "test buffers must be unpadded (normalize() treats the map as contiguous)")
        CVPixelBufferLockBaseAddress(pb, [])
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt16.self)
        for (i, bits) in halfs(values).enumerated() { base[i] = bits }
        CVPixelBufferUnlockBaseAddress(pb, [])
        return pb
    }

    private func read(_ pb: CVPixelBuffer) -> [Float] {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let count = CVPixelBufferGetWidth(pb) * CVPixelBufferGetHeight(pb)
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt16.self)
        return floats(Array(UnsafeBufferPointer(start: base, count: count)))
    }

    /// Synthetic AVDepthData: a left-to-right disparity ramp (near on the right).
    private func makeDepthData(width: Int = 64, height: Int = 48) throws -> AVDepthData {
        var values: [Float] = []
        for _ in 0..<height {
            for x in 0..<width { values.append(0.2 + 1.8 * Float(x) / Float(width - 1)) }
        }
        let bits = halfs(values)
        let data = bits.withUnsafeBufferPointer { Data(buffer: $0) }
        let description: [String: Any] = [
            "Width": width,
            "Height": height,
            "BytesPerRow": width * 2,
            "PixelFormat": Int(kCVPixelFormatType_DisparityFloat16),
        ]
        let dictionary: [AnyHashable: Any] = [
            kCGImageAuxiliaryDataInfoData: data,
            kCGImageAuxiliaryDataInfoDataDescription: description,
            kCGImageAuxiliaryDataInfoMetadata: CGImageMetadataCreateMutable(),
        ]
        return try AVDepthData(fromDictionaryRepresentation: dictionary)
    }

    private func pixelSize(_ image: UIImage) -> CGSize {
        CGSize(width: image.cgImage?.width ?? 0, height: image.cgImage?.height ?? 0)
    }

    // MARK: - float16 <-> float32

    func testFloat16To32DecodesKnownBitPatterns() {
        var input = halfBits.map(\.1)
        let output = Deepsi.float16to32(&input, count: input.count)
        XCTAssertEqual(output, halfBits.map(\.0))
    }

    func testFloat32To16EncodesKnownValues() {
        var input = halfBits.map(\.0)
        let output = Deepsi.float32to16(&input, count: input.count)
        XCTAssertEqual(output, halfBits.map(\.1))
    }

    func testFloat16RoundTripIsLosslessForRepresentableValues() {
        var values: [Float] = [0, 0.25, 0.5, 0.75, 1, 3.5, 1024, 65504]
        var encoded = Deepsi.float32to16(&values, count: values.count)
        XCTAssertEqual(Deepsi.float16to32(&encoded, count: encoded.count), values)
    }

    // MARK: - Front-camera normalization

    func testVectorNormalizeMapsMinToZeroAndMaxToOne() throws {
        let pb = try disparityBuffer(width: 32, height: 1, values: Array(repeating: 0, count: 32))
        let out = pb.vectorNormalize(targetVector: [2, 4, 6, 10])
        XCTAssertEqual(out, [0, 0.25, 0.5, 1])
    }

    func testNormalizeStretchesDisparityMonotonically() throws {
        let width = 32, height = 4
        let values = (0..<(width * height)).map { 0.5 + Float($0) / 128 } // 0.5 ... ~1.49
        let pb = try disparityBuffer(width: width, height: height, values: values)

        pb.normalize()

        let out = read(pb)
        XCTAssertEqual(out.first ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(out.last ?? -1, 1, accuracy: 0.001)
        XCTAssertEqual(out.min(), 0)
        XCTAssertEqual(out.max(), 1)
        XCTAssertTrue(zip(out, out.dropFirst()).allSatisfy { $0 <= $1 }, "order of depths must be preserved")
    }

    func testNormalizeFlatFrameProducesNoNaN() throws {
        // A flat front-camera frame (e.g. lens covered): max == min.
        let pb = try disparityBuffer(width: 32, height: 2, values: Array(repeating: 0.7, count: 64))
        pb.normalize()
        let out = read(pb)
        XCTAssertFalse(out.contains { $0.isNaN }, "flat disparity must not divide by zero")
        XCTAssertEqual(Set(out), [0], "a flat map sits entirely at the minimum")
    }

    func testVectorNormalizeFlatVectorProducesNoNaN() throws {
        let pb = try disparityBuffer(width: 32, height: 1, values: Array(repeating: 0, count: 32))
        let out = pb.vectorNormalize(targetVector: [3, 3, 3])
        XCTAssertFalse(out.contains { $0.isNaN })
        XCTAssertEqual(out, [0, 0, 0])
    }

    // MARK: - depthMapTransformedImage

    func testRearPortraitRotatesTheMapAndCropsToViewPort() throws {
        let depth = try makeDepthData() // 64 x 48 landscape sensor map
        let image = try XCTUnwrap(depth.depthMapTransformedImage(
            orientation: .portrait, viewPort: CGRect(x: 0, y: 0, width: 48, height: 64), colorTheme: .red))
        XCTAssertEqual(pixelSize(image), CGSize(width: 48, height: 64), "portrait rotates the sensor map upright")
    }

    func testLandscapeKeepsSensorAspectAndViewPortCropApplies() throws {
        let depth = try makeDepthData()
        for orientation in [UIInterfaceOrientation.landscapeLeft, .landscapeRight] {
            let full = try XCTUnwrap(depth.depthMapTransformedImage(
                orientation: orientation, viewPort: CGRect(x: 0, y: 0, width: 64, height: 48), colorTheme: .red))
            XCTAssertEqual(pixelSize(full), CGSize(width: 64, height: 48))
            let cropped = try XCTUnwrap(depth.depthMapTransformedImage(
                orientation: orientation, viewPort: CGRect(x: 0, y: 0, width: 20, height: 10), colorTheme: .red))
            XCTAssertEqual(pixelSize(cropped), CGSize(width: 20, height: 10))
        }
    }

    func testEveryOrientationBothCamerasRenders() throws {
        let depth = try makeDepthData()
        for rear in [true, false] {
            for orientation in [UIInterfaceOrientation.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight] {
                let image = depth.depthMapTransformedImage(
                    orientation: orientation, viewPort: CGRect(x: 0, y: 0, width: 40, height: 40),
                    colorTheme: .blue, rearCamera: rear)
                XCTAssertEqual(image.map(pixelSize), CGSize(width: 40, height: 40),
                               "rear=\(rear) orientation=\(orientation.rawValue)")
            }
        }
    }

    func testThemeColorsTheNearEnd() throws {
        let depth = try makeDepthData()
        let port = CGRect(x: 0, y: 0, width: 64, height: 48)
        let red = try XCTUnwrap(depth.depthMapTransformedImage(orientation: .landscapeRight, viewPort: port, colorTheme: .red))
        let blue = try XCTUnwrap(depth.depthMapTransformedImage(orientation: .landscapeRight, viewPort: port, colorTheme: .blue))
        XCTAssertNotEqual(red.pngData(), blue.pngData(), "the theme must change the rendering")

        // Near (high disparity) pixels take the theme's hue.
        let redNear = pixel(red, x: 63, y: 24), blueNear = pixel(blue, x: 63, y: 24)
        XCTAssertGreaterThan(redNear[0], redNear[2], "red theme: near pixels are red-dominant")
        XCTAssertGreaterThan(blueNear[2], blueNear[0], "blue theme: near pixels are blue-dominant")
    }

    func testFrontCameraFlatFrameStillRenders() throws {
        // All-equal disparity through the front-camera normalize path.
        let width = 32, height = 32
        let bits = halfs(Array(repeating: 0.6, count: width * height))
        let dictionary: [AnyHashable: Any] = [
            kCGImageAuxiliaryDataInfoData: bits.withUnsafeBufferPointer { Data(buffer: $0) },
            kCGImageAuxiliaryDataInfoDataDescription: [
                "Width": width, "Height": height, "BytesPerRow": width * 2,
                "PixelFormat": Int(kCVPixelFormatType_DisparityFloat16),
            ] as [String: Any],
            kCGImageAuxiliaryDataInfoMetadata: CGImageMetadataCreateMutable(),
        ]
        let depth = try AVDepthData(fromDictionaryRepresentation: dictionary)
        let image = depth.depthMapTransformedImage(orientation: .portrait, viewPort: CGRect(x: 0, y: 0, width: 32, height: 32),
                                                   colorTheme: .green, rearCamera: false)
        XCTAssertNotNil(image)
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) -> [Int] {
        guard let cg = image.cgImage else { return [] }
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Bitmap origin is bottom-left; image row y counts from the top.
        ctx.draw(cg, in: CGRect(x: -x, y: -(cg.height - 1 - y), width: cg.width, height: cg.height))
        return px.map(Int.init)
    }
}
