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
