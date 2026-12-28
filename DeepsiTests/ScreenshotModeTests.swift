//
//  ScreenshotModeTests.swift
//  DeepsiTests
//
//  Hermetic tests for the screenshot-mode plumbing: launch-argument parsing
//  (arguments injected — ProcessInfo is never consulted), the decolorize →
//  re-colorize fixture path (DepthColorizer), and the mock gallery album.
//  Fixture images are synthesized in a temp directory, so no bundled assets
//  or Photos access are involved.
//

import XCTest
import CoreImage
import CoreMedia
import Photos
import UIKit
@testable import Deepsi

final class ScreenshotModeTests: XCTestCase {

    // MARK: - Launch-argument parsing

    func testValueForFlagReturnsFollowingArgument() {
        let args = ["app", "-DeepsiScreenshotMode", "1", "-DeepsiScreenshotScene", "gallery"]
        XCTAssertEqual(ScreenshotMode.value(for: "-DeepsiScreenshotMode", in: args), "1")
        XCTAssertEqual(ScreenshotMode.value(for: "-DeepsiScreenshotScene", in: args), "gallery")
        XCTAssertNil(ScreenshotMode.value(for: "-Missing", in: args))
        XCTAssertNil(ScreenshotMode.value(for: "gallery", in: args), "flag at the end has no value")
    }

    func testIsActiveRequiresModeFlagSetToOne() {
        XCTAssertTrue(ScreenshotMode.isActive(in: ["-DeepsiScreenshotMode", "1"]))
        XCTAssertFalse(ScreenshotMode.isActive(in: ["-DeepsiScreenshotMode", "0"]))
        XCTAssertFalse(ScreenshotMode.isActive(in: []))
        XCTAssertFalse(ScreenshotMode.isActive, "the test process must not be in screenshot mode")
    }

    func testSceneParsing() {
        func scene(_ name: String) -> ScreenshotScene? {
            ScreenshotMode.scene(in: ["-DeepsiScreenshotMode", "1", "-DeepsiScreenshotScene", name])
        }
        XCTAssertEqual(scene("live-blue"), .liveBlue)
        XCTAssertEqual(scene("live-alt"), .liveAlt)
        XCTAssertEqual(scene("gallery"), .gallery)
        XCTAssertNil(scene("bogus"))
        XCTAssertNil(ScreenshotMode.scene(in: ["-DeepsiScreenshotScene", "gallery"]),
                     "scene requires the mode flag too")
    }

    func testSceneThemes() {
        XCTAssertEqual(ScreenshotScene.liveBlue.theme, .blue)
        XCTAssertEqual(ScreenshotScene.liveAlt.theme, .orange)
        XCTAssertEqual(ScreenshotScene.gallery.theme, .blue)
        XCTAssertNotEqual(ScreenshotScene.liveBlue.theme, ScreenshotScene.liveAlt.theme,
                          "scene 02 must show a visibly different theme")
    }

    // MARK: - Simulated scans

    func testEveryBundledScanLoadsAndHoldsDepth() throws {
        for scan in SampleScan.allCases {
            let pixels = scan.pixels
            XCTAssertEqual(pixels.count, SampleScan.width * SampleScan.height, "scan-\(scan.rawValue).png is missing or the wrong size")
            XCTAssertGreaterThan(Set(pixels).count, 60, "\(scan.rawValue) has hardly any depth in it")
            XCTAssertNotNil(SampleScan.disparity(pixels))
        }
    }

    /// The live path (GPU, CIColorMap) and the preview path (plain arithmetic) must agree, or the store pictures
    /// would promise colors the camera doesn't give.
    @MainActor
    func testLiveAndPreviewColorsAgree() throws {
        let pixels = SampleScan.dog.pixels
        let port = CGRect(x: 0, y: 0, width: SampleScan.width, height: SampleScan.height)
        for look in [DepthLook.heat(.ironbow), .heat(.spectrum), .duo(.miami)] {
            let ramp = try XCTUnwrap(look.fixedRamp)
            let live = try XCTUnwrap(DepthColorizer.colorize(disparity: XCTUnwrap(SampleScan.disparity(pixels)), viewPort: port,
                                                             colorTheme: .red, table: ScanPainter.lookupTable(ramp))?.cgImage)
            var rgba = [UInt8](repeating: 0, count: pixels.count * 4)
            let context = try XCTUnwrap(CGContext(data: &rgba, width: SampleScan.width, height: SampleScan.height, bitsPerComponent: 8,
                                                  bytesPerRow: SampleScan.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(live, in: port)
            let painted = ramp.paint(pixels)
            var off = 0
            for i in stride(from: 0, to: rgba.count, by: 4 * 37) {
                if (0..<3).contains(where: { abs(Int(rgba[i + $0]) - Int(painted[i + $0])) > 14 }) { off += 1 }
            }
            XCTAssertLessThan(off, 40, "\(look.id): the live colors differ from the previews in \(off) of \(rgba.count / 148) samples")
        }
    }

    func testNewScenesParseAndOnlyOldOnesNeedTheRecording() {
        for name in ["live-heat", "live-duo", "live-night", "live-free", "looks", "packs", "mixer", "album"] {
            let scene = ScreenshotMode.scene(in: ["-DeepsiScreenshotMode", "1", "-DeepsiScreenshotScene", name])
            XCTAssertNotNil(scene?.scan, name)
        }
        XCTAssertNil(ScreenshotScene.liveBlue.scan)
    }

    // MARK: - Decolorize (colorized render → disparity proxy)

    private let context = CIContext(options: nil)

    /// Render a CIImage region to RGBA8 and return the red channel of the
    /// pixel at (x, y) — y in top-left bitmap coordinates.
    private func redValue(of image: CIImage, x: Int, y: Int) -> Double {
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(image, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: x, y: y, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return Double(pixel[0]) / 255.0
    }

    /// A synthetic "previous DeepSi capture": a horizontal dark → blue
    /// colorized gradient, exactly the shape of the app's colorize output.
    private func colorizedFixture(size: CGSize = CGSize(width: 64, height: 32)) -> CIImage {
        let image = UIImage(size: size, colorsArr: [UIColor.black.cgColor, UIColor.systemBlue.cgColor])!
        return CIImage(cgImage: image.cgImage!)
    }

    func testDisparityProxyIsMonotoneAndFullRange() throws {
        let proxy = try XCTUnwrap(DepthColorizer.disparityProxy(from: colorizedFixture()))
        // The fixture renders at device scale — sample by extent fractions.
        let extent = proxy.extent
        let midY = Int(extent.midY)
        var previous = -1.0
        var samples: [Double] = []
        for fraction in stride(from: 0.03, through: 0.97, by: 0.94 / 7.0) {
            let x = Int(extent.minX + extent.width * fraction)
            let value = redValue(of: proxy, x: x, y: midY)
            samples.append(value)
            XCTAssertGreaterThanOrEqual(value + 0.02, previous,
                                        "disparity proxy must be monotone along the gradient")
            previous = value
        }
        let lo = try XCTUnwrap(samples.first), hi = try XCTUnwrap(samples.last)
        XCTAssertLessThan(lo, 0.2, "normalized proxy should start near 0")
        XCTAssertGreaterThan(hi, 0.8, "normalized proxy should end near 1")
    }

    func testValueRangeOfFlatImageOffersNoStretch() throws {
        let flat = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5))
            .cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
        let range = try XCTUnwrap(DepthColorizer.valueRange(of: flat))
        XCTAssertEqual(range.min, range.max, accuracy: 0.01)
        // normalized() must hand back a usable image rather than divide by ~0.
        XCTAssertNotNil(DepthColorizer.normalized(flat))
    }

    // MARK: - Re-colorize through the real path

    func testColorizeMatchesViewPortAndDiffersAcrossThemes() throws {
        let viewPort = CGRect(x: 0, y: 0, width: 64, height: 32)
        let proxy = try XCTUnwrap(DepthColorizer.disparityProxy(from: colorizedFixture()))
        let blue = try XCTUnwrap(DepthColorizer.colorize(disparity: proxy, viewPort: viewPort,
                                                         colorTheme: DepthColorTheme.blue.uiColor))
        let orange = try XCTUnwrap(DepthColorizer.colorize(disparity: proxy, viewPort: viewPort,
                                                           colorTheme: DepthColorTheme.orange.uiColor))
        XCTAssertEqual(blue.size.width, viewPort.width, accuracy: 0.5)
        XCTAssertEqual(blue.size.height, viewPort.height, accuracy: 0.5)
        XCTAssertNotEqual(blue.pngData(), orange.pngData(),
                          "different themes must produce different renders")
    }

    func testAspectFillMatchesViewPortFromLandscapeSource() {
        let source = colorizedFixture(size: CGSize(width: 96, height: 44)) // landscape, like the fixtures
        let portrait = CGRect(x: 0, y: 0, width: 44, height: 96)
        let filled = DepthColorizer.aspectFill(source, to: portrait)
        XCTAssertEqual(filled.extent, portrait, "aspect-fill must produce exactly the view port")
    }

    // MARK: - Fixtures directory + mock album

    /// Write the synthetic colorized gradient as frame-01..04.png in a temp
    /// fixtures directory.
    private func makeFixturesDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("deepsi-screenshot-fixtures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let image = UIImage(size: CGSize(width: 64, height: 32),
                            colorsArr: [UIColor.black.cgColor, UIColor.systemBlue.cgColor])!
        let png = try XCTUnwrap(image.pngData())
        for name in ["frame-01.png", "frame-02.png", "frame-03.png", "frame-04.png"] {
            try png.write(to: dir.appendingPathComponent(name))
        }
        return dir
    }

    func testFixturesDirectoryPrefersLaunchArgumentPath() throws {
        let dir = try makeFixturesDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let args = ["-DeepsiScreenshotMode", "1", "-DeepsiScreenshotFixtures", dir.path]
        XCTAssertEqual(ScreenshotMode.fixturesDirectory(in: args)?.standardizedFileURL.path,
                       dir.standardizedFileURL.path)
        XCTAssertNil(ScreenshotMode.fixturesDirectory(in: ["-DeepsiScreenshotFixtures", "/nonexistent-path-xyz"]),
                     "a missing launch-arg path must not resolve")
    }

    func testLiveImageRendersAtRequestedViewPort() throws {
        let dir = try makeFixturesDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let args = ["-DeepsiScreenshotMode", "1", "-DeepsiScreenshotFixtures", dir.path]
        let viewPort = CGRect(x: 0, y: 0, width: 50, height: 100)
        let image = try XCTUnwrap(ScreenshotMode.liveImage(scene: .liveBlue, viewPort: viewPort, in: args))
        XCTAssertEqual(image.size.width, viewPort.width, accuracy: 0.5)
        XCTAssertEqual(image.size.height, viewPort.height, accuracy: 0.5)
        XCTAssertNil(ScreenshotMode.liveImage(scene: .liveBlue, viewPort: .zero, in: args),
                     "zero view port must not render")
    }

    func testGalleryItemsBuildTheMockAlbum() throws {
        let dir = try makeFixturesDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let args = ["-DeepsiScreenshotMode", "1", "-DeepsiScreenshotFixtures", dir.path]
        let items = ScreenshotMode.galleryItems(in: args)
        XCTAssertEqual(items.count, 5)
        XCTAssertTrue(items[0].isVideo, "first tile is the depth video")
        XCTAssertEqual(items.filter(\.isVideo).count, 1)
        XCTAssertTrue(ScreenshotMode.galleryItems(in: ["-DeepsiScreenshotFixtures", dir.path]).isEmpty,
                      "no mock album outside screenshot mode")
    }
}

#if DEBUG
/// The DEBUG-only UI-test mode layered on the screenshot rig.
final class UITestModeTests: XCTestCase {

    func testIsActiveRequiresItsOwnFlag() {
        XCTAssertTrue(UITestMode.isActive(in: ["-DeepsiUITestMode", "1"]))
        XCTAssertFalse(UITestMode.isActive(in: ["-DeepsiUITestMode", "0"]))
        XCTAssertFalse(UITestMode.isActive(in: ["-DeepsiScreenshotMode", "1"]),
                       "the screenshot rig alone is not UI-test mode")
        XCTAssertFalse(UITestMode.isActive, "the unit-test host never runs in UI-test mode")
    }

    func testGalleryFixtureDefaultsToPopulated() {
        XCTAssertEqual(UITestMode.gallery(in: []), .populated)
        XCTAssertEqual(UITestMode.gallery(in: ["-DeepsiUITestGallery", "empty"]), .empty)
        XCTAssertEqual(UITestMode.gallery(in: ["-DeepsiUITestGallery", "bogus"]), .populated)
    }

    func testSyntheticFramesAreOnAnExact30fpsGrid() {
        let still = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let frames = UITestMode.syntheticFrames(from: still, count: 4)
        XCTAssertEqual(frames.count, 4)
        let seconds = frames.compactMap { ($0["time"] as? CMTime)?.seconds }
        XCTAssertEqual(seconds, [0, 1.0 / 30, 2.0 / 30, 3.0 / 30].map { ($0 * 600).rounded(.down) / 600 })
        XCTAssertTrue(frames.allSatisfy { ($0["image"] as? UIImage) === still })
    }

    func testFixtureVideoURLFindsTheDepthVideo() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let args = ["-DeepsiScreenshotFixtures", dir.path]
        XCTAssertNil(UITestMode.fixtureVideoURL(in: args))
        FileManager.default.createFile(atPath: dir.appendingPathComponent("frame-01.png").path, contents: Data())
        FileManager.default.createFile(atPath: dir.appendingPathComponent("DEEPSI-Video-x.mp4").path, contents: Data())
        XCTAssertEqual(UITestMode.fixtureVideoURL(in: args)?.lastPathComponent, "DEEPSI-Video-x.mp4")
    }

    func testInMemoryLibrarySavesThroughPhotoManager() throws {
        let library = InMemoryPhotoLibrary()
        let manager = PhotoManager(albumName: "DeepSi", library: library)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        let saved = expectation(description: "image saved")
        manager.save(image) { ok, error in
            XCTAssertTrue(ok)
            XCTAssertNil(error)
            saved.fulfill()
        }
        wait(for: [saved], timeout: 5)
        XCTAssertEqual(library.savedImages.count, 1)

        let missing = expectation(description: "missing video rejected")
        manager.save(URL(fileURLWithPath: "/nonexistent/video.mp4")) { ok, _ in
            XCTAssertFalse(ok, "a video that was never written is not a save")
            missing.fulfill()
        }
        wait(for: [missing], timeout: 5)
        XCTAssertTrue(library.savedVideos.isEmpty)
    }

    func testSilentRecorderReportsNoAudio() {
        let recorder = SilentAudioRecorder()
        recorder.start()
        let stopped = expectation(description: "stopped")
        recorder.stop { url in
            XCTAssertNil(url)
            stopped.fulfill()
        }
        wait(for: [stopped], timeout: 1)
    }

    func testDetailMediaTypes() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        XCTAssertEqual(DetailMedia.image(image).mediaType, .image)
        XCTAssertEqual(DetailMedia.video(URL(fileURLWithPath: "/tmp/x.mp4")).mediaType, .video)
    }
}
#endif
