//
//  ScreenshotMode.swift
//  Deepsi
//
//  House screenshot-mode pattern (launch arguments read via ProcessInfo):
//
//      -DeepsiScreenshotMode 1
//      -DeepsiScreenshotScene <live-blue|live-alt|gallery>
//      -DeepsiScreenshotFixtures </abs/path/to/screenshot-fixtures>
//
//  renders deterministic App Store scenes from REAL depth captures
//  (docs/screenshot-fixtures — the user's own depth silhouette, provided
//  knowingly) instead of streaming the sensor:
//
//    • DepthMapViewController skips AVCaptureSession entirely and feeds a
//      fixture still through the SAME colorize path (systemBackground →
//      theme gradient + CIColorMap, see DepthColorizer) the sensor uses.
//    • GalleryView swaps the Photos-album fetch for an in-memory mock
//      "DeepSi album" (no PHPhotoLibrary call — TCC stays clean).
//
//  The fixtures are already-colorized RGB depth renders, so each still is
//  first DECOLORIZED back to a grayscale disparity proxy (max-RGB, monotone
//  in the original disparity because the gradient runs dark background →
//  theme color), range-normalized, then RE-COLORIZED per scene theme through
//  the real pipeline — so every theme renders the genuine capture.
//
//  Fixture resolution: the -DeepsiScreenshotFixtures path (the simulator
//  shares the host filesystem) with a fallback to Documents/
//  screenshot-fixtures inside the app container (the capture script copies
//  them there after install, belt and braces).
//

import UIKit
import CoreImage

enum ScreenshotScene: String {
    case liveBlue = "live-blue"
    case liveAlt = "live-alt"
    case gallery

    /// Theme the scene renders with. Scene 02 shows the same capture in a
    /// contrasting theme (orange — the most "thermal" of the 12 themes);
    /// the gallery's backdrop stays on the default blue.
    var theme: DepthColorTheme {
        switch self {
        case .liveBlue, .gallery: return .blue
        case .liveAlt: return .orange
        }
    }
}

enum ScreenshotMode {

    static let modeFlag = "-DeepsiScreenshotMode"
    static let sceneFlag = "-DeepsiScreenshotScene"
    static let fixturesFlag = "-DeepsiScreenshotFixtures"

    /// The wave frame the live scenes render.
    static let liveFixtureName = "frame-01.png"

    // MARK: - Launch-argument parsing (injectable for tests)

    static var isActive: Bool { isActive(in: ProcessInfo.processInfo.arguments) }
    static var scene: ScreenshotScene? { scene(in: ProcessInfo.processInfo.arguments) }

    static func value(for flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    static func isActive(in arguments: [String]) -> Bool {
        value(for: modeFlag, in: arguments) == "1"
    }

    static func scene(in arguments: [String]) -> ScreenshotScene? {
        guard isActive(in: arguments) else { return nil }
        return value(for: sceneFlag, in: arguments).flatMap(ScreenshotScene.init(rawValue:))
    }

    // MARK: - Fixtures

    static func fixturesDirectory(in arguments: [String] = ProcessInfo.processInfo.arguments) -> URL? {
        if let path = value(for: fixturesFlag, in: arguments),
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        // Fallback: the capture script copies the fixtures into the app
        // container's Documents/screenshot-fixtures after install.
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        if let fallback = documents?.appendingPathComponent("screenshot-fixtures", isDirectory: true),
           FileManager.default.fileExists(atPath: fallback.path) {
            return fallback
        }
        return nil
    }

    /// Load a fixture still and decolorize it back to a disparity proxy,
    /// ready for re-colorizing through the real pipeline.
    static func fixtureDisparity(named name: String,
                                 in arguments: [String] = ProcessInfo.processInfo.arguments) -> CIImage? {
        guard let directory = fixturesDirectory(in: arguments),
              let still = CIImage(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return DepthColorizer.disparityProxy(from: still)
    }

    // MARK: - Live scene render

    /// Render the live-view still for a scene: fixture → disparity proxy →
    /// aspect-fill to the view port → the real colorize path.
    static func liveImage(scene: ScreenshotScene, viewPort: CGRect,
                          in arguments: [String] = ProcessInfo.processInfo.arguments) -> UIImage? {
        guard viewPort.width > 0, viewPort.height > 0,
              let disparity = fixtureDisparity(named: liveFixtureName, in: arguments) else { return nil }
        let filled = DepthColorizer.aspectFill(disparity, to: viewPort)
        return DepthColorizer.colorize(disparity: filled, viewPort: viewPort,
                                       colorTheme: scene.theme.uiColor)
    }

    // MARK: - Mock "DeepSi album" (gallery scene)

    struct GalleryItem: Identifiable {
        let id = UUID()
        let image: UIImage
        let isVideo: Bool
    }

    /// The mock album: the fixture video (its wave frame as the thumbnail)
    /// plus the other stills, each colorized in the theme it was
    /// "captured" with — a plausible spread of past captures.
    static func galleryItems(in arguments: [String] = ProcessInfo.processInfo.arguments) -> [GalleryItem] {
        guard isActive(in: arguments) else { return [] }
        let album: [(file: String, theme: DepthColorTheme, isVideo: Bool)] = [
            ("frame-01.png", .blue, true),    // the depth video (wave)
            ("frame-04.png", .mint, false),
            ("frame-02.png", .purple, false),
            ("frame-03.png", .orange, false),
            ("frame-01.png", .cyan, false),
        ]
        return album.compactMap { entry in
            guard let disparity = fixtureDisparity(named: entry.file, in: arguments) else { return nil }
            guard let image = DepthColorizer.colorize(disparity: disparity,
                                                      viewPort: disparity.extent,
                                                      colorTheme: entry.theme.uiColor) else { return nil }
            return GalleryItem(image: image, isVideo: entry.isVideo)
        }
    }
}
