//
//  DeepsiIntentServices.swift
//  Deepsi
//
//  Testable façades over Deepsi's hardware-independent pipelines so the
//  App Intents route through the real code (VideoWriter, the DeepSi
//  Photos album) while tests can substitute mocks.
//
//  Live depth capture itself (LiDAR / TrueDepth / dual camera) is
//  device-only and intentionally NOT exposed here.
//

import AVFoundation
import AppIntents
import Photos
import UIKit

// MARK: - Errors

enum DeepsiIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noFrames
    case invalidImage
    case invalidAudio
    case videoWriteFailed
    case photosNotAuthorized
    case noCaptures
    case invalidColorTheme(String)
    case tooManyFrames
    case imageTooLarge
    case audioTooLarge
    case videoTooLarge
    case invalidFrameRate
    case proRequired

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noFrames:
            return "No frame images were provided."
        case .invalidImage:
            return "One of the inputs couldn't be read as an image."
        case .invalidAudio:
            return "The audio input couldn't be read."
        case .videoWriteFailed:
            return "DeepSi couldn't write the video."
        case .photosNotAuthorized:
            return "DeepSi doesn't have access to your Photos library. Grant access in Settings."
        case .noCaptures:
            return "No captures were found in your DeepSi album."
        case .tooManyFrames:
            return "Too many frames were provided for one video."
        case .imageTooLarge:
            return "One of the frame images is too large to make into a video."
        case .audioTooLarge:
            return "The audio file is too large."
        case .videoTooLarge:
            return "The video would be too large. Use fewer frames or smaller images."
        case .invalidFrameRate:
            return "The frame rate must be between 1 and 120."
        case .proRequired:
            return "This needs DeepSi Pro. Open DeepSi to unlock it."
        case .invalidColorTheme(let value):
            return "\"\(value)\" isn't a DeepSi color theme. Use one of: \(DepthColorTheme.allCases.map(\.rawValue).joined(separator: ", "))."
        }
    }
}

// MARK: - Make Video input limits

/// Bounds for the Make Video intent. Its frames and audio come from
/// whatever a Shortcut (or another app's Shortcuts action) passes in, and the
/// intent runs in a memory-limited process: unbounded input crashes the
/// app/extension (jetsam) instead of failing with an error.
enum MakeVideoLimits {
    static let maxFrames = 1800
    /// Longest side of a frame, in pixels.
    static let maxFrameDimension: CGFloat = 8192
    /// Pixels per frame (8192 x 4096). One 32-bit pixel buffer of this size is 128 MiB.
    static let maxFramePixels: CGFloat = 33_554_432
    static let maxAudioBytes = 128 * 1024 * 1024
    static let maxEstimatedOutputBytes = 512 * 1024 * 1024
    static let fpsRange = 1...120

    static func isValid(frameSize size: CGSize) -> Bool {
        size.width >= 1 && size.height >= 1
            && size.width <= maxFrameDimension && size.height <= maxFrameDimension
            && size.width * size.height <= maxFramePixels
    }

    /// Upper-bound estimate of the encoded file: the writer's average bitrate
    /// (VideoWriter.bitsPerPixelPerFrame, 1 Mbps floor) over the duration.
    static func estimatedOutputBytes(frameSize size: CGSize, frameCount: Int, fps: Int) -> Double {
        let bitrate = max(Double(VideoWriter.minimumAverageBitRate),
                          VideoWriter.bitsPerPixelPerFrame * Double(size.width) * Double(size.height) * Double(fps))
        return bitrate / 8 * Double(frameCount) / Double(max(1, fps))
    }
}

// MARK: - Color themes (mirrors DepthMapViewController.colors)

enum DepthColorTheme: String, CaseIterable, AppEnum {
    case red, orange, yellow, green, mint, cyan, blue, purple, fill, brown, gray, darkGray

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Color Theme")
    static let caseDisplayRepresentations: [DepthColorTheme: DisplayRepresentation] = [
        .red: "Red", .orange: "Orange", .yellow: "Yellow", .green: "Green",
        .mint: "Mint", .cyan: "Cyan", .blue: "Blue", .purple: "Purple",
        .fill: "Fill", .brown: "Brown", .gray: "Gray", .darkGray: "Dark Gray",
    ]

    var uiColor: UIColor {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .systemMint
        case .cyan: return .cyan
        case .blue: return .blue
        case .purple: return .purple
        case .fill: return .systemFill
        case .brown: return .brown
        case .gray: return .gray
        case .darkGray: return .darkGray
        }
    }

    static func matching(_ color: UIColor) -> DepthColorTheme? {
        allCases.first { $0.uiColor == color }
    }
}

// MARK: - Settings

enum DeepsiSettings {
    static var defaults: UserDefaults = .standard
    static let colorThemeKey = "DEEPSI.colorTheme"
    /// Posted when the color theme is changed via App Intents so a live
    /// depth session can recolor immediately.
    static let colorThemeChangedNotification = Notification.Name("DEEPSI.colorThemeChanged")

    static var colorTheme: DepthColorTheme {
        get {
            guard let raw = defaults.string(forKey: colorThemeKey),
                  let theme = DepthColorTheme(rawValue: raw) else { return .blue }
            return theme
        }
        set {
            defaults.set(newValue.rawValue, forKey: colorThemeKey)
            // A theme set on its own (Shortcuts) is also the look to show.
            defaults.removeObject(forKey: lookKey)
        }
    }

    static let lookKey = "DEEPSI.look"
    static let customLooksKey = "DEEPSI.customLooks"

    /// The chosen look when it is not one of the 12 themes.
    static var lookID: String? { defaults.string(forKey: lookKey) }

    /// What to show is `LookSession.saved`: it also depends on what is unlocked.
    static func save(_ look: DepthLook) {
        if case .theme(let theme) = look { colorTheme = theme } else { defaults.set(look.id, forKey: lookKey) }
    }

    static var customLooks: CustomLooks {
        get { defaults.data(forKey: customLooksKey).flatMap { try? JSONDecoder().decode(CustomLooks.self, from: $0) } ?? CustomLooks() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: customLooksKey) }
    }
}

// MARK: - Video composition (routes through the real VideoWriter)

protocol VideoComposing {
    func makeVideo(frames: [UIImage], fps: Int, size: CGSize, audio: URL?) async throws -> URL
}

final class DeepsiVideoComposer: VideoComposing {
    func makeVideo(frames: [UIImage], fps: Int, size: CGSize, audio: URL?) async throws -> URL {
        guard !frames.isEmpty else { throw DeepsiIntentError.noFrames }
        guard MakeVideoLimits.fpsRange.contains(fps) else { throw DeepsiIntentError.invalidFrameRate }
        let scale = CMTimeScale(600)
        let imageArray: [[String: Any]] = frames.enumerated().map { index, image in
            [
                "image": image,
                "time": CMTime(value: CMTimeValue(Double(index) * 600.0 / Double(fps)), timescale: scale),
            ]
        }
        let writer = VideoWriter()
        return try await withCheckedThrowingContinuation { continuation in
            writer.saveVideo(imageArray: imageArray, fps: fps, size: size, audio: audio) { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: error ?? DeepsiIntentError.videoWriteFailed)
                }
            }
        }
    }
}

// MARK: - Capture library (the DeepSi Photos album)

enum CaptureKind: String, AppEnum {
    case any, photos, videos

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Capture Kind")
    static let caseDisplayRepresentations: [CaptureKind: DisplayRepresentation] = [
        .any: "Any", .photos: "Photos", .videos: "Videos",
    ]
}

struct CaptureItem {
    let filename: String
    let data: Data
    let isVideo: Bool
}

protocol CaptureLibrary {
    func latestCaptures(limit: Int, kind: CaptureKind) async throws -> [CaptureItem]
}

/// One album fetch result: how many assets matched, and an exporter for
/// the asset at an index (newest first). A seam so the library logic is
/// testable without PhotoKit.
protocol CaptureAssetList {
    var count: Int { get }
    func export(at index: Int) async throws -> CaptureItem?
}

/// The PhotoKit calls DeepsiCaptureLibrary depends on.
protocol CaptureAssetSource {
    func requestAuthorization() async -> PHAuthorizationStatus
    /// Assets of the named album matching `options`, or nil when no such
    /// album exists.
    func assets(inAlbumNamed name: String, options: PHFetchOptions) -> CaptureAssetList?
}

final class DeepsiCaptureLibrary: CaptureLibrary {
    private let albumName = "DeepSi"
    private let source: CaptureAssetSource

    init(source: CaptureAssetSource = PhotoKitCaptureSource()) {
        self.source = source
    }

    /// Newest-first, optionally filtered to one media type.
    static func assetFetchOptions(kind: CaptureKind) -> PHFetchOptions {
        let assetOptions = PHFetchOptions()
        assetOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        switch kind {
        case .photos: assetOptions.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue)
        case .videos: assetOptions.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.video.rawValue)
        case .any: break
        }
        return assetOptions
    }

    static func filename(localIdentifier: String, isVideo: Bool) -> String {
        "DeepSi \(localIdentifier.prefix(8)).\(isVideo ? "mp4" : "jpg")"
    }

    func latestCaptures(limit: Int, kind: CaptureKind) async throws -> [CaptureItem] {
        let status = await source.requestAuthorization()
        guard status == .authorized || status == .limited else {
            throw DeepsiIntentError.photosNotAuthorized
        }

        guard let fetchResult = source.assets(inAlbumNamed: albumName, options: Self.assetFetchOptions(kind: kind)) else {
            throw DeepsiIntentError.noCaptures
        }

        var items: [CaptureItem] = []
        for index in 0..<min(limit, fetchResult.count) {
            if let item = try await fetchResult.export(at: index) {
                items.append(item)
            }
        }
        guard !items.isEmpty else { throw DeepsiIntentError.noCaptures }
        return items
    }
}

/// Production CaptureAssetSource: PHPhotoLibrary + PHImageManager.
struct PhotoKitCaptureSource: CaptureAssetSource {
    func requestAuthorization() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func assets(inAlbumNamed name: String, options: PHFetchOptions) -> CaptureAssetList? {
        let albumOptions = PHFetchOptions()
        albumOptions.predicate = NSPredicate(format: "title = %@", name)
        guard let album = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: albumOptions).firstObject else {
            return nil
        }
        return PhotoKitAssetList(fetchResult: PHAsset.fetchAssets(in: album, options: options))
    }
}

struct PhotoKitAssetList: CaptureAssetList {
    let fetchResult: PHFetchResult<PHAsset>

    var count: Int { fetchResult.count }

    func export(at index: Int) async throws -> CaptureItem? {
        let asset = fetchResult.object(at: index)
        if asset.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            let url: URL? = await withCheckedContinuation { continuation in
                PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                    continuation.resume(returning: (avAsset as? AVURLAsset)?.url)
                }
            }
            // Mapped, not copied: a video can be hundreds of MB and up to 50 are exported.
            guard let url, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            return CaptureItem(filename: DeepsiCaptureLibrary.filename(localIdentifier: asset.localIdentifier, isVideo: true), data: data, isVideo: true)
        } else {
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false
            let data: Data? = await withCheckedContinuation { continuation in
                PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                    continuation.resume(returning: data)
                }
            }
            guard let data else { return nil }
            return CaptureItem(filename: DeepsiCaptureLibrary.filename(localIdentifier: asset.localIdentifier, isVideo: false), data: data, isVideo: false)
        }
    }
}

// MARK: - Providers (tests inject mocks here)

enum DeepsiIntentServices {
    static var makeVideoComposer: () -> VideoComposing = { DeepsiVideoComposer() }
    static var makeCaptureLibrary: () -> CaptureLibrary = { DeepsiCaptureLibrary() }
    /// Whether DeepSi Pro is unlocked. Tests replace it.
    static var isPro: () async -> Bool = { await MainActor.run { ProStore.shared.isPro } }
}
