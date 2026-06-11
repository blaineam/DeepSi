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

    func makeVideo(frames: [UIImage], fps: Int, size: CGSize, audio: URL?) async throws -> URL {
        lastFrames = frames
        lastFps = fps
        lastSize = size
        lastAudio = audio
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
        DeepsiIntentServices.makeCaptureLibrary = { [unowned self] in self.library }
        testDefaults = UserDefaults(suiteName: suiteName)
        testDefaults.removePersistentDomain(forName: suiteName)
        DeepsiSettings.defaults = testDefaults
    }

    override func tearDown() {
        DeepsiIntentServices.makeVideoComposer = { DeepsiVideoComposer() }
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
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioURL.path))
        XCTAssertEqual(audioURL.pathExtension, "m4a")
        try? FileManager.default.removeItem(at: audioURL)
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
