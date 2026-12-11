//
//  DeepsiIntents.swift
//  Deepsi
//
//  App Intents for DeepSi's hardware-independent operations:
//  - Make Depth Video: compose image frames (+ optional audio) into an
//    mp4 via the same VideoWriter the capture pipeline uses.
//  - Get Latest Captures: export recent photos/videos from the DeepSi
//    album as files for chaining.
//  - Get/Set Setting: the depth color theme.
//
//  Live depth capture (LiDAR / TrueDepth) is device-only and not
//  exposed as an intent.
//

import AppIntents
import UIKit

// MARK: - Make Depth Video

struct MakeDepthVideoIntent: AppIntent, ProgressReportingIntent {
    static let title: LocalizedStringResource = "Make Video from Frames"
    static let description = IntentDescription(
        "Composes image frames into an mp4 video using DeepSi's video pipeline, optionally with an audio track. Returns the video file.",
        categoryName: "Video",
        resultValueName: "Video"
    )

    @Parameter(
        title: "Frames",
        description: "The images to use as video frames, in order.",
        supportedContentTypes: [.image, .jpeg, .png, .heic, .tiff]
    )
    var frames: [IntentFile]

    @Parameter(
        title: "Frames Per Second",
        description: "Playback rate of the frames (1–120).",
        default: 60,
        inclusiveRange: (1, 120)
    )
    var fps: Int

    @Parameter(
        title: "Audio",
        description: "Optional audio track for the video.",
        supportedContentTypes: [.audio, .mpeg4Audio, .wav, .mp3]
    )
    var audio: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Make a video from \(\.$frames) at \(\.$fps) fps") {
            \.$audio
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard await DeepsiIntentServices.isPro() else { throw DeepsiIntentError.proRequired }
        guard !frames.isEmpty else { throw DeepsiIntentError.noFrames }
        // Every limit is checked BEFORE anything is decoded, written or encoded.
        guard frames.count <= MakeVideoLimits.maxFrames else { throw DeepsiIntentError.tooManyFrames }
        guard MakeVideoLimits.fpsRange.contains(fps) else { throw DeepsiIntentError.invalidFrameRate }
        if let audio, audio.data.count > MakeVideoLimits.maxAudioBytes {
            throw DeepsiIntentError.audioTooLarge
        }
        progress.totalUnitCount = Int64(frames.count) + 1

        // Load frames sequentially (never concurrently) so the composed
        // video uses EXACTLY the order Shortcuts provided in `frames`.
        // Every frame (not just the first) is bounded: each one is later
        // drawn into a full-size pixel buffer.
        var images: [UIImage] = []
        for file in frames {
            guard let image = UIImage(data: file.data) else {
                throw DeepsiIntentError.invalidImage
            }
            let frameSize = CGSize(width: image.size.width * image.scale,
                                   height: image.size.height * image.scale)
            guard MakeVideoLimits.isValid(frameSize: frameSize) else {
                throw DeepsiIntentError.imageTooLarge
            }
            images.append(image)
            progress.completedUnitCount += 1
        }

        // UIImage.size is in points: multiply by scale so the video is
        // encoded at the source's true PIXEL dimensions (no implicit
        // downscale of the original image quality).
        let first = images[0]
        let pixelSize = CGSize(
            width: first.size.width * first.scale,
            height: first.size.height * first.scale
        )
        guard MakeVideoLimits.estimatedOutputBytes(frameSize: pixelSize, frameCount: images.count, fps: fps)
                <= Double(MakeVideoLimits.maxEstimatedOutputBytes) else {
            throw DeepsiIntentError.videoTooLarge
        }

        // Intermediates live in the temp directory; do not leave user media
        // behind on ANY exit path (success, thrown error or cancellation).
        var audioURL: URL?
        var videoURL: URL?
        defer {
            if let videoURL { try? FileManager.default.removeItem(at: videoURL) }
            if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
        }

        if let audio {
            // The extension comes from an untrusted, caller-supplied filename:
            // allow-list it instead of splicing it into a path.
            let rawExt = (audio.filename as NSString).pathExtension.lowercased()
            let allowedExts: Set<String> = ["m4a", "aac", "wav", "mp3", "caf", "aif", "aiff", "mp4"]
            let url = FileNamer().new(name: "IntentAudio", ext: allowedExts.contains(rawExt) ? rawExt : "m4a")
            audioURL = url
            do {
                try audio.data.write(to: url)
            } catch {
                throw DeepsiIntentError.invalidAudio
            }
        }

        let composer = DeepsiIntentServices.makeVideoComposer()
        let composed = try await composer.makeVideo(
            frames: images,
            fps: fps,
            size: pixelSize,
            audio: audioURL
        )
        videoURL = composed
        progress.completedUnitCount = progress.totalUnitCount

        // Mapped, not copied: the encoded file can be large.
        guard let data = try? Data(contentsOf: composed, options: .mappedIfSafe) else {
            throw DeepsiIntentError.videoWriteFailed
        }
        return .result(value: IntentFile(data: data, filename: "DeepSi Video.mp4", type: .mpeg4Movie))
    }
}

// MARK: - Get Latest Captures

struct GetLatestCapturesIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Captures"
    static let description = IntentDescription(
        "Exports your most recent DeepSi depth captures (photos and videos from the DeepSi album) as files.",
        categoryName: "Library",
        resultValueName: "Captures"
    )

    @Parameter(
        title: "Kind",
        description: "Limit the result to photos or videos.",
        default: .any
    )
    var kind: CaptureKind

    @Parameter(
        title: "Count",
        description: "How many recent captures to return (1–50).",
        default: 1,
        inclusiveRange: (1, 50)
    )
    var count: Int

    /// Exports the user's private photos/videos as files: never allow it
    /// to run from a locked device (Siri / Shortcuts on the Lock Screen).
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    static var parameterSummary: some ParameterSummary {
        Summary("Get the \(\.$count) latest \(\.$kind) captures")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let library = DeepsiIntentServices.makeCaptureLibrary()
        let items = try await library.latestCaptures(limit: count, kind: kind)
        let files = items.map { item in
            IntentFile(data: item.data, filename: item.filename, type: item.isVideo ? .mpeg4Movie : .jpeg)
        }
        return .result(value: files)
    }
}

// MARK: - Settings

enum DeepsiSettingOption: String, AppEnum {
    case colorTheme

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "DeepSi Setting")
    static let caseDisplayRepresentations: [DeepsiSettingOption: DisplayRepresentation] = [
        .colorTheme: "Color Theme",
    ]
}

struct GetDeepsiSettingIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Setting"
    static let description = IntentDescription(
        "Reads one of DeepSi's settings.",
        categoryName: "Settings",
        resultValueName: "Setting Value"
    )

    @Parameter(title: "Setting")
    var setting: DeepsiSettingOption

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$setting)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        switch setting {
        case .colorTheme:
            return .result(value: DeepsiSettings.colorTheme.rawValue)
        }
    }
}

struct SetDeepsiSettingIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Setting"
    static let description = IntentDescription(
        "Changes one of DeepSi's settings.",
        categoryName: "Settings"
    )

    @Parameter(title: "Setting")
    var setting: DeepsiSettingOption

    @Parameter(title: "Value", description: "For Color Theme: red, orange, yellow, green, mint, cyan, blue, purple, fill, brown, gray, or darkGray.")
    var value: String

    static var parameterSummary: some ParameterSummary {
        Summary("Set \(\.$setting) to \(\.$value)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        switch setting {
        case .colorTheme:
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let theme = DepthColorTheme(rawValue: trimmed)
                    ?? DepthColorTheme.allCases.first(where: { $0.rawValue.lowercased() == trimmed.lowercased() }) else {
                throw DeepsiIntentError.invalidColorTheme(value)
            }
            if !ProAccess.isFree(theme), !(await DeepsiIntentServices.isPro()) { throw DeepsiIntentError.proRequired }
            DeepsiSettings.colorTheme = theme
            NotificationCenter.default.post(name: DeepsiSettings.colorThemeChangedNotification, object: nil)
            return .result(value: theme.rawValue)
        }
    }
}

// MARK: - App Shortcuts

struct DeepsiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetLatestCapturesIntent(),
            phrases: [
                "Get my latest \(.applicationName) capture",
                "Get my latest \(.applicationName) captures",
            ],
            shortTitle: "Latest Captures",
            systemImageName: "cube.transparent"
        )
    }
}
