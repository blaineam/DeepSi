//
//  AppIntentsTests.swift
//  DeepsiTests
//
//  Hermetic tests for DeepSi's App Intents: the video composer and
//  capture library are mocked (no AVFoundation writing, no Photos),
//  and settings use an isolated UserDefaults suite.
//

import XCTest
import AppIntents
@testable import Deepsi

// MARK: - Mocks

final class MockVideoComposer: VideoComposing {
    var result: URL?
    private(set) var lastFrames: [UIImage] = []
    private(set) var lastFps: Int?
    private(set) var lastSize: CGSize?
    private(set) var lastAudio: URL?
    /// Whether the audio temp file existed (with these bytes) when the composer ran.
    private(set) var audioExistedDuringCompose = false
    /// The audio bytes as they were when the composer ran (the intent deletes the temp file afterwards).
    private(set) var audioBytesDuringCompose: Data?
    var callCount = 0

    func makeVideo(frames: [UIImage], fps: Int, size: CGSize, audio: URL?) async throws -> URL {
        lastFrames = frames
        lastFps = fps
        lastSize = size
        lastAudio = audio
        callCount += 1
        audioExistedDuringCompose = audio.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        audioBytesDuringCompose = audio.flatMap { try? Data(contentsOf: $0) }
        guard let result else { throw DeepsiIntentError.videoWriteFailed }
        return result
    }
}

final class MockCaptureLibrary: CaptureLibrary {
    var items: [CaptureItem] = []
    var error: Error?
    private(set) var lastLimit: Int?
    private(set) var lastKind: CaptureKind?

    func latestCaptures(limit: Int, kind: CaptureKind) async throws -> [CaptureItem] {
        lastLimit = limit
        lastKind = kind
        if let error { throw error }
        return Array(items.prefix(limit))
    }
}

// MARK: - Tests

final class AppIntentsTests: XCTestCase {

    private var composer: MockVideoComposer!
    private var library: MockCaptureLibrary!
    private var testDefaults: UserDefaults!
    private let suiteName = "DeepsiAppIntentsTests"

    override func setUp() {
        super.setUp()
        composer = MockVideoComposer()
        library = MockCaptureLibrary()
        DeepsiIntentServices.makeVideoComposer = { [unowned self] in self.composer }
        DeepsiIntentServices.isPro = { true }
        DeepsiIntentServices.makeCaptureLibrary = { [unowned self] in self.library }
        testDefaults = UserDefaults(suiteName: suiteName)
        testDefaults.removePersistentDomain(forName: suiteName)
        DeepsiSettings.defaults = testDefaults
    }

    override func tearDown() {
        DeepsiIntentServices.makeVideoComposer = { DeepsiVideoComposer() }
        DeepsiIntentServices.isPro = { await MainActor.run { ProStore.shared.isPro } }
        DeepsiIntentServices.makeCaptureLibrary = { DeepsiCaptureLibrary() }
        DeepsiSettings.defaults = .standard
        testDefaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func makeImageFile(width: CGFloat = 16, height: CGFloat = 16) -> IntentFile {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1 // deterministic pixel size regardless of simulator screen scale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let image = renderer.image { ctx in
            UIColor.cyan.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return IntentFile(data: image.pngData()!, filename: "frame.png", type: .png)
    }

    private func makeTempVideoURL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mock-\(UUID().uuidString).mp4")
        try Data([0x00, 0x01, 0x02, 0x03]).write(to: url)
        return url
    }

    // MARK: MakeDepthVideoIntent

    func testMakeDepthVideo_composesFramesAndReturnsFile() async throws {
        composer.result = try makeTempVideoURL()

        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile(), makeImageFile(), makeImageFile()]
        intent.fps = 30
        intent.audio = nil

        let result = try await intent.perform()

        XCTAssertEqual(composer.lastFrames.count, 3)
        XCTAssertEqual(composer.lastFps, 30)
        XCTAssertEqual(composer.lastSize, CGSize(width: 16, height: 16))
        XCTAssertNil(composer.lastAudio)
        let file = try XCTUnwrap(result.value)
        XCTAssertEqual(file.filename, "DeepSi Video.mp4")
        XCTAssertGreaterThan(file.data.count, 0)
    }

    /// The composed video must use EXACTLY the order Shortcuts provided in
    /// the [IntentFile] array — including a shuffled, non-monotonic input.
    /// Each frame's width encodes its identity.
    func testMakeDepthVideo_preservesShuffledInputFrameOrder() async throws {
        composer.result = try makeTempVideoURL()

        let shuffledWidths: [CGFloat] = [20, 17, 23, 16, 21, 18, 22, 19]
        let intent = MakeDepthVideoIntent()
        intent.frames = shuffledWidths.map { makeImageFile(width: $0, height: 16) }
        intent.fps = 30
        intent.audio = nil

        _ = try await intent.perform()

        let receivedWidths = composer.lastFrames.map { $0.size.width * $0.scale }
        XCTAssertEqual(receivedWidths, shuffledWidths, "Composer must receive frames in the exact input order")
        // The composition size must be the FIRST frame's true pixel size.
        XCTAssertEqual(composer.lastSize, CGSize(width: 20, height: 16))
    }

    func testMakeDepthVideo_withAudio_passesAudioURL() async throws {
        composer.result = try makeTempVideoURL()

        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile()]
        intent.fps = 60
        intent.audio = IntentFile(data: Data([0x01, 0x02]), filename: "track.m4a", type: .mpeg4Audio)

        _ = try await intent.perform()

        let audioURL = try XCTUnwrap(composer.lastAudio)
        XCTAssertTrue(composer.audioExistedDuringCompose, "the audio file must exist while the composer runs")
        XCTAssertEqual(audioURL.pathExtension, "m4a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path), "the audio temp file must be removed after export")
    }

    // MARK: Make Video input limits / temp cleanup (security hardening)

    private func performExpecting(_ intent: MakeDepthVideoIntent, _ expected: (DeepsiIntentError) -> Bool,
                                  file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await intent.perform()
            XCTFail("Expected the intent to throw", file: file, line: line)
        } catch let error as DeepsiIntentError {
            XCTAssertTrue(expected(error), "Wrong error: \(error)", file: file, line: line)
        } catch {
            XCTFail("Wrong error type: \(error)", file: file, line: line)
        }
    }

    func testMakeDepthVideo_tooManyFrames_rejectedBeforeDecoding() async throws {
        composer.result = try makeTempVideoURL()
        let one = makeImageFile()
        let intent = MakeDepthVideoIntent()
        intent.frames = Array(repeating: one, count: MakeVideoLimits.maxFrames + 1)
        intent.fps = 30
        await performExpecting(intent, { if case .tooManyFrames = $0 { return true } else { return false } })
        XCTAssertEqual(composer.callCount, 0)
    }

    func testMakeDepthVideo_maxFramesIsAccepted() async throws {
        composer.result = try makeTempVideoURL()
        let intent = MakeDepthVideoIntent()
        intent.frames = Array(repeating: makeImageFile(width: 2, height: 2), count: MakeVideoLimits.maxFrames)
        intent.fps = 120
        _ = try await intent.perform()
        XCTAssertEqual(composer.lastFrames.count, MakeVideoLimits.maxFrames)
    }

    /// The old size check only looked at the FIRST frame; a later oversized
    /// frame went straight into a full-size pixel buffer.
    func testMakeDepthVideo_oversizedLaterFrame_isRejected() async throws {
        composer.result = try makeTempVideoURL()
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile(), makeImageFile(width: MakeVideoLimits.maxFrameDimension + 1, height: 1)]
        intent.fps = 30
        await performExpecting(intent, { if case .imageTooLarge = $0 { return true } else { return false } })
        XCTAssertEqual(composer.callCount, 0)
    }

    func testMakeDepthVideo_oversizedFirstFrame_isRejected() async throws {
        composer.result = try makeTempVideoURL()
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile(width: MakeVideoLimits.maxFrameDimension + 1, height: 1)]
        intent.fps = 30
        await performExpecting(intent, { if case .imageTooLarge = $0 { return true } else { return false } })
    }

    func testMakeVideoLimits_frameSizeBounds() {
        XCTAssertTrue(MakeVideoLimits.isValid(frameSize: CGSize(width: 3840, height: 2160)))
        XCTAssertTrue(MakeVideoLimits.isValid(frameSize: CGSize(width: 8192, height: 4096)))
        XCTAssertFalse(MakeVideoLimits.isValid(frameSize: CGSize(width: 8192, height: 8192)), "area cap: 256 MiB per pixel buffer")
        XCTAssertFalse(MakeVideoLimits.isValid(frameSize: CGSize(width: 16384, height: 16384)))
        XCTAssertFalse(MakeVideoLimits.isValid(frameSize: CGSize(width: 8193, height: 1)))
        XCTAssertFalse(MakeVideoLimits.isValid(frameSize: CGSize(width: 0, height: 100)))
    }

    func testMakeVideoLimits_estimatedOutputIsBounded() {
        let sane = MakeVideoLimits.estimatedOutputBytes(frameSize: CGSize(width: 1920, height: 1080), frameCount: 600, fps: 60)
        XCTAssertLessThan(sane, Double(MakeVideoLimits.maxEstimatedOutputBytes))
        let huge = MakeVideoLimits.estimatedOutputBytes(frameSize: CGSize(width: 8192, height: 4096), frameCount: MakeVideoLimits.maxFrames, fps: 60)
        XCTAssertGreaterThan(huge, Double(MakeVideoLimits.maxEstimatedOutputBytes))
    }

    func testMakeDepthVideo_invalidFps_isRejected() async throws {
        composer.result = try makeTempVideoURL()
        for badFps in [0, -5, 121] {
            let intent = MakeDepthVideoIntent()
            intent.frames = [makeImageFile()]
            intent.fps = badFps
            await performExpecting(intent, { if case .invalidFrameRate = $0 { return true } else { return false } })
        }
        XCTAssertEqual(composer.callCount, 0)
    }

    func testMakeDepthVideo_oversizedAudio_isRejectedBeforeWriting() async throws {
        composer.result = try makeTempVideoURL()
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile()]
        intent.fps = 30
        intent.audio = IntentFile(data: Data(count: MakeVideoLimits.maxAudioBytes + 1), filename: "big.m4a", type: .mpeg4Audio)
        await performExpecting(intent, { if case .audioTooLarge = $0 { return true } else { return false } })
        XCTAssertEqual(composer.callCount, 0)
    }

    func testMakeDepthVideo_audioExtensionIsAllowListed() async throws {
        composer.result = try makeTempVideoURL()
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile()]
        intent.fps = 30
        intent.audio = IntentFile(data: Data([0x01]), filename: "../../evil.sh", type: .audio)
        _ = try await intent.perform()
        let audioURL = try XCTUnwrap(composer.lastAudio)
        XCTAssertEqual(audioURL.pathExtension, "m4a")
        XCTAssertEqual(audioURL.deletingLastPathComponent().standardizedFileURL,
                       FileManager.default.temporaryDirectory.standardizedFileURL)
    }

    /// If the composer fails, the audio temp file written for it must not leak.
    func testMakeDepthVideo_composerFailure_removesAudioTempFile() async throws {
        composer.result = nil // makeVideo throws videoWriteFailed
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile()]
        intent.fps = 30
        intent.audio = IntentFile(data: Data([0x01, 0x02]), filename: "track.m4a", type: .mpeg4Audio)
        await performExpecting(intent, { if case .videoWriteFailed = $0 { return true } else { return false } })
        let audioURL = try XCTUnwrap(composer.lastAudio)
        XCTAssertTrue(composer.audioExistedDuringCompose)
        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path), "audio temp file leaked after a failed composition")
    }

    func testMakeDepthVideo_successRemovesComposedVideoTempFile() async throws {
        let video = try makeTempVideoURL()
        composer.result = video
        let intent = MakeDepthVideoIntent()
        intent.frames = [makeImageFile()]
        intent.fps = 30
        let result = try await intent.perform()
        XCTAssertGreaterThan(try XCTUnwrap(result.value).data.count, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: video.path), "composed mp4 temp file must be removed after export")
    }

    // MARK: Authentication

    func testGetLatestCaptures_requiresDeviceUnlock() {
        XCTAssertEqual(GetLatestCapturesIntent.authenticationPolicy, .requiresAuthentication,
                       "exporting private photos/videos must not run from a locked device")
    }

    func testMakeDepthVideo_emptyFrames_throwsNoFrames() async {
        let intent = MakeDepthVideoIntent()
        intent.frames = []
        intent.fps = 60

        do {
            _ = try await intent.perform()
            XCTFail("Expected noFrames")
        } catch let error as DeepsiIntentError {
            guard case .noFrames = error else { return XCTFail("Wrong error: \(error)") }
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }

    func testMakeDepthVideo_invalidImage_throwsInvalidImage() async {
        let intent = MakeDepthVideoIntent()
        intent.frames = [IntentFile(data: Data("garbage".utf8), filename: "bad.png", type: .png)]
        intent.fps = 60

        do {
            _ = try await intent.perform()
            XCTFail("Expected invalidImage")
        } catch let error as DeepsiIntentError {
            guard case .invalidImage = error else { return XCTFail("Wrong error: \(error)") }
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }

    // MARK: GetLatestCapturesIntent

    func testGetLatestCaptures_returnsFilesWithKindAndLimit() async throws {
        library.items = [
            CaptureItem(filename: "DeepSi a.jpg", data: Data([0x01]), isVideo: false),
            CaptureItem(filename: "DeepSi b.mp4", data: Data([0x02]), isVideo: true),
        ]

        let intent = GetLatestCapturesIntent()
        intent.kind = .any
        intent.count = 2

        let result = try await intent.perform()

        XCTAssertEqual(library.lastLimit, 2)
        XCTAssertEqual(library.lastKind, .any)
        let files = try XCTUnwrap(result.value)
        XCTAssertEqual(files.map(\.filename), ["DeepSi a.jpg", "DeepSi b.mp4"])
    }

    func testGetLatestCaptures_unauthorized_throws() async {
        library.error = DeepsiIntentError.photosNotAuthorized

        let intent = GetLatestCapturesIntent()
        intent.kind = .photos
        intent.count = 1

        do {
            _ = try await intent.perform()
            XCTFail("Expected photosNotAuthorized")
        } catch let error as DeepsiIntentError {
            guard case .photosNotAuthorized = error else { return XCTFail("Wrong error: \(error)") }
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }

    // MARK: Settings intents

    func testGetSetting_colorTheme_defaultsToBlue() async throws {
        let intent = GetDeepsiSettingIntent()
        intent.setting = .colorTheme
        let result = try await intent.perform()
        XCTAssertEqual(result.value, "blue")
    }

    func testSetThenGetSetting_colorTheme_roundTrips() async throws {
        let set = SetDeepsiSettingIntent()
        set.setting = .colorTheme
        set.value = "purple"
        let setResult = try await set.perform()
        XCTAssertEqual(setResult.value, "purple")
        XCTAssertEqual(DeepsiSettings.colorTheme, .purple)

        let get = GetDeepsiSettingIntent()
        get.setting = .colorTheme
        let getResult = try await get.perform()
        XCTAssertEqual(getResult.value, "purple")
    }

    func testWithoutPro_lockedThemeAndVideoAreRefused_freeThemeStillWorks() async throws {
        DeepsiIntentServices.isPro = { false }

        let locked = SetDeepsiSettingIntent()
        locked.setting = .colorTheme
        locked.value = "purple"
        do {
            _ = try await locked.perform()
            XCTFail("a Pro theme must need Pro")
        } catch let error as DeepsiIntentError {
            guard case .proRequired = error else { return XCTFail("Wrong error: \(error)") }
        }
        XCTAssertNotEqual(DeepsiSettings.colorTheme, .purple)

        let free = SetDeepsiSettingIntent()
        free.setting = .colorTheme
        free.value = "green"
        let freeResult = try await free.perform()
        XCTAssertEqual(freeResult.value, "green")

        composer.result = try makeTempVideoURL()
        let video = MakeDepthVideoIntent()
        video.frames = [makeImageFile()]
        video.fps = 30
        video.audio = nil
        do {
            _ = try await video.perform()
            XCTFail("video must need Pro")
        } catch let error as DeepsiIntentError {
            guard case .proRequired = error else { return XCTFail("Wrong error: \(error)") }
        }
        XCTAssertTrue(composer.lastFrames.isEmpty, "nothing may be composed without Pro")
    }

    func testSetSetting_colorTheme_caseInsensitive() async throws {
        let set = SetDeepsiSettingIntent()
        set.setting = .colorTheme
        set.value = " DarkGray "
        let result = try await set.perform()
        XCTAssertEqual(result.value, "darkGray")
    }

    func testSetSetting_invalidColorTheme_throws() async {
        let set = SetDeepsiSettingIntent()
        set.setting = .colorTheme
        set.value = "ultraviolet"
        do {
            _ = try await set.perform()
            XCTFail("Expected invalidColorTheme")
        } catch let error as DeepsiIntentError {
            guard case .invalidColorTheme = error else { return XCTFail("Wrong error: \(error)") }
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }

    func testSetSetting_colorTheme_postsChangeNotification() async throws {
        let expectation = expectation(forNotification: DeepsiSettings.colorThemeChangedNotification, object: nil)
        let set = SetDeepsiSettingIntent()
        set.setting = .colorTheme
        set.value = "mint"
        _ = try await set.perform()
        await fulfillment(of: [expectation], timeout: 2.0)
    }

    // MARK: DepthColorTheme

    func testDepthColorTheme_coversAllControllerColorsAndRoundTrips() {
        let controllerColors: [UIColor] = [
            .red, .orange, .yellow, .green, .systemMint, .cyan,
            .blue, .purple, .systemFill, .brown, .gray, .darkGray,
        ]
        XCTAssertEqual(DepthColorTheme.allCases.count, controllerColors.count)
        for color in controllerColors {
            let theme = DepthColorTheme.matching(color)
            XCTAssertNotNil(theme, "No theme for color \(color)")
            XCTAssertEqual(theme?.uiColor, color)
        }
    }
}
