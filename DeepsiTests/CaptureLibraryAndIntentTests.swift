//
//  CaptureLibraryAndIntentTests.swift
//  DeepsiTests
//
//  The real DeepsiCaptureLibrary (Get Latest Captures) over a fake
//  CaptureAssetSource, plus the intent edge cases the mock-composer tests
//  don't reach (audio extension fallback, whitespace trimming, the
//  invalid-theme message).
//

import XCTest
import AppIntents
import Photos
@testable import Deepsi

final class FakeCaptureAssetList: CaptureAssetList {
    var items: [CaptureItem?]
    private(set) var exportedIndices: [Int] = []
    init(_ items: [CaptureItem?]) { self.items = items }
    var count: Int { items.count }
    func export(at index: Int) async throws -> CaptureItem? {
        exportedIndices.append(index)
        return items[index]
    }
}

final class FakeCaptureAssetSource: CaptureAssetSource {
    var status: PHAuthorizationStatus = .authorized
    /// nil = the DeepSi album doesn't exist.
    var list: FakeCaptureAssetList? = FakeCaptureAssetList([])
    private(set) var requestedAlbum: String?
    private(set) var requestedOptions: PHFetchOptions?

    func requestAuthorization() async -> PHAuthorizationStatus { status }
    func assets(inAlbumNamed name: String, options: PHFetchOptions) -> CaptureAssetList? {
        requestedAlbum = name
        requestedOptions = options
        return list
    }
}

final class CaptureLibraryTests: XCTestCase {

    private func item(_ name: String, video: Bool = false) -> CaptureItem {
        CaptureItem(filename: name, data: Data(name.utf8), isVideo: video)
    }

    private func expectError(_ expected: DeepsiIntentError, _ body: () async throws -> Void,
                             file: StaticString = #filePath, line: UInt = #line) async {
        do {
            try await body()
            XCTFail("expected \(expected)", file: file, line: line)
        } catch let error as DeepsiIntentError {
            XCTAssertEqual(String(describing: error), String(describing: expected), file: file, line: line)
        } catch {
            XCTFail("wrong error \(error)", file: file, line: line)
        }
    }

    // MARK: fetch options

    func testFetchOptionsAreNewestFirst() {
        for kind in [CaptureKind.any, .photos, .videos] {
            let sort = DeepsiCaptureLibrary.assetFetchOptions(kind: kind).sortDescriptors
            XCTAssertEqual(sort?.first?.key, "creationDate")
            XCTAssertEqual(sort?.first?.ascending, false)
        }
    }

    func testKindPredicates() {
        XCTAssertNil(DeepsiCaptureLibrary.assetFetchOptions(kind: .any).predicate)
        XCTAssertEqual(DeepsiCaptureLibrary.assetFetchOptions(kind: .photos).predicate,
                       NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue))
        XCTAssertEqual(DeepsiCaptureLibrary.assetFetchOptions(kind: .videos).predicate,
                       NSPredicate(format: "mediaType = %d", PHAssetMediaType.video.rawValue))
    }

    func testFilenames() {
        XCTAssertEqual(DeepsiCaptureLibrary.filename(localIdentifier: "ABCDEFGH-1234/L0/001", isVideo: false), "DeepSi ABCDEFGH.jpg")
        XCTAssertEqual(DeepsiCaptureLibrary.filename(localIdentifier: "ABCDEFGH-1234/L0/001", isVideo: true), "DeepSi ABCDEFGH.mp4")
        XCTAssertEqual(DeepsiCaptureLibrary.filename(localIdentifier: "AB", isVideo: true), "DeepSi AB.mp4")
    }

    // MARK: latestCaptures

    func testQueriesTheDeepSiAlbumWithTheKindOptions() async throws {
        let source = FakeCaptureAssetSource()
        source.list = FakeCaptureAssetList([item("a")])
        _ = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 1, kind: .videos)
        XCTAssertEqual(source.requestedAlbum, "DeepSi")
        XCTAssertEqual(source.requestedOptions?.predicate,
                       NSPredicate(format: "mediaType = %d", PHAssetMediaType.video.rawValue))
    }

    func testReturnsTheFirstLimitItemsInOrder() async throws {
        let source = FakeCaptureAssetSource()
        let list = FakeCaptureAssetList([item("1"), item("2"), item("3"), item("4")])
        source.list = list
        let items = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 2, kind: .any)
        XCTAssertEqual(items.map(\.filename), ["1", "2"])
        XCTAssertEqual(list.exportedIndices, [0, 1], "only the requested newest assets are exported")
    }

    func testLimitIsClampedToTheAvailableCount() async throws {
        let source = FakeCaptureAssetSource()
        source.list = FakeCaptureAssetList([item("1"), item("2", video: true)])
        let items = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 50, kind: .any)
        XCTAssertEqual(items.map(\.filename), ["1", "2"])
        XCTAssertEqual(items.map(\.isVideo), [false, true])
    }

    func testFailedExportsAreSkipped() async throws {
        let source = FakeCaptureAssetSource()
        source.list = FakeCaptureAssetList([nil, item("2"), nil])
        let items = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 3, kind: .any)
        XCTAssertEqual(items.map(\.filename), ["2"])
    }

    func testLimitedAuthorizationIsAccepted() async throws {
        let source = FakeCaptureAssetSource()
        source.status = .limited
        source.list = FakeCaptureAssetList([item("1")])
        let items = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 1, kind: .any)
        XCTAssertEqual(items.count, 1)
    }

    func testDeniedAuthorizationThrowsPhotosNotAuthorized() async {
        for status in [PHAuthorizationStatus.denied, .restricted, .notDetermined] {
            let source = FakeCaptureAssetSource()
            source.status = status
            source.list = FakeCaptureAssetList([item("1")])
            await expectError(.photosNotAuthorized) {
                _ = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 1, kind: .any)
            }
            XCTAssertNil(source.requestedAlbum, "the library must not be read without access")
        }
    }

    func testMissingAlbumThrowsNoCaptures() async {
        let source = FakeCaptureAssetSource()
        source.list = nil
        await expectError(.noCaptures) {
            _ = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 1, kind: .any)
        }
    }

    func testEmptyAlbumThrowsNoCaptures() async {
        let source = FakeCaptureAssetSource()
        await expectError(.noCaptures) {
            _ = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 5, kind: .photos)
        }
    }

    func testAllExportsFailingThrowsNoCaptures() async {
        let source = FakeCaptureAssetSource()
        source.list = FakeCaptureAssetList([nil, nil])
        await expectError(.noCaptures) {
            _ = try await DeepsiCaptureLibrary(source: source).latestCaptures(limit: 2, kind: .any)
        }
    }

    // MARK: GetLatestCapturesIntent through the REAL library

    func testIntentExportsJpegAndMp4FilesFromTheRealLibrary() async throws {
        let source = FakeCaptureAssetSource()
        source.list = FakeCaptureAssetList([item("DeepSi A.jpg"), item("DeepSi B.mp4", video: true)])
        DeepsiIntentServices.makeCaptureLibrary = { DeepsiCaptureLibrary(source: source) }
        defer { DeepsiIntentServices.makeCaptureLibrary = { DeepsiCaptureLibrary() } }

        let intent = GetLatestCapturesIntent()
        intent.kind = .any
        intent.count = 2
        let result = try await intent.perform()
        let files = try XCTUnwrap(result.value)
        XCTAssertEqual(files.map(\.filename), ["DeepSi A.jpg", "DeepSi B.mp4"])
        XCTAssertEqual(files.map(\.type), [.jpeg, .mpeg4Movie])
        XCTAssertEqual(files[0].data, Data("DeepSi A.jpg".utf8))
    }
}

final class IntentEdgeCaseTests: XCTestCase {

    private var composer: MockVideoComposer!
    private var defaults: UserDefaults!
    private let suite = "IntentEdgeCaseTests"

    override func setUp() {
        super.setUp()
        composer = MockVideoComposer()
        DeepsiIntentServices.makeVideoComposer = { [unowned self] in self.composer }
        DeepsiIntentServices.isPro = { true }
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        DeepsiSettings.defaults = defaults
    }

    override func tearDown() {
        DeepsiIntentServices.makeVideoComposer = { DeepsiVideoComposer() }
        DeepsiIntentServices.isPro = { await MainActor.run { ProStore.shared.isPro } }
        DeepsiSettings.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func pngFile() -> IntentFile {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 6), format: format).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 6))
        }
        return IntentFile(data: image.pngData()!, filename: "f.png", type: .png)
    }

    private func mockVideo() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("edge-\(UUID().uuidString).mp4")
        try Data([1, 2, 3]).write(to: url)
        return url
    }

    func testAudioWithoutExtensionIsWrittenAsM4A() async throws {
        composer.result = try mockVideo()
        let intent = MakeDepthVideoIntent()
        intent.frames = [pngFile()]
        intent.fps = 30
        intent.audio = IntentFile(data: Data([9, 8, 7]), filename: "Recording", type: .audio)
        _ = try await intent.perform()
        let audio = try XCTUnwrap(composer.lastAudio)
        defer { try? FileManager.default.removeItem(at: audio) }
        XCTAssertEqual(audio.pathExtension, "m4a")
        let bytes = try XCTUnwrap(composer.audioBytesDuringCompose, "the audio file existed when the composer ran")
        XCTAssertFalse(bytes.isEmpty)
        XCTAssertEqual(bytes, Data([9, 8, 7]), "the audio bytes are passed through untouched")
    }

    func testAudioKeepsItsOwnExtension() async throws {
        composer.result = try mockVideo()
        let intent = MakeDepthVideoIntent()
        intent.frames = [pngFile()]
        intent.fps = 30
        intent.audio = IntentFile(data: Data([1]), filename: "song.wav", type: .wav)
        _ = try await intent.perform()
        let audio = try XCTUnwrap(composer.lastAudio)
        defer { try? FileManager.default.removeItem(at: audio) }
        XCTAssertEqual(audio.pathExtension, "wav")
    }

    func testFpsExtremesArePassedThrough() async throws {
        for fps in [1, 120] {
            composer.result = try mockVideo()
            let intent = MakeDepthVideoIntent()
            intent.frames = [pngFile(), pngFile()]
            intent.fps = fps
            _ = try await intent.perform()
            XCTAssertEqual(composer.lastFps, fps)
            XCTAssertEqual(composer.lastSize, CGSize(width: 10, height: 6))
        }
    }

    func testMissingComposerOutputThrowsVideoWriteFailed() async throws {
        // Composer reports a URL that doesn't exist on disk.
        composer.result = FileManager.default.temporaryDirectory.appendingPathComponent("gone-\(UUID().uuidString).mp4")
        let intent = MakeDepthVideoIntent()
        intent.frames = [pngFile()]
        intent.fps = 30
        do {
            _ = try await intent.perform()
            XCTFail("expected videoWriteFailed")
        } catch DeepsiIntentError.videoWriteFailed {
        } catch {
            XCTFail("wrong error \(error)")
        }
    }

    func testSetSettingTrimsWhitespaceAndNewlines() async throws {
        let intent = SetDeepsiSettingIntent()
        intent.setting = .colorTheme
        intent.value = "  Purple \n"
        let result = try await intent.perform()
        XCTAssertEqual(result.value, "purple")
        XCTAssertEqual(DeepsiSettings.colorTheme, .purple)
    }

    func testSetSettingAcceptsCamelCaseThemeInAnyCase() async throws {
        let intent = SetDeepsiSettingIntent()
        intent.setting = .colorTheme
        intent.value = "DARKGRAY"
        _ = try await intent.perform()
        XCTAssertEqual(DeepsiSettings.colorTheme, .darkGray)
    }

    func testInvalidThemeDoesNotChangeTheSetting() async {
        DeepsiSettings.colorTheme = .green
        let intent = SetDeepsiSettingIntent()
        intent.setting = .colorTheme
        intent.value = "chartreuse"
        _ = try? await intent.perform()
        XCTAssertEqual(DeepsiSettings.colorTheme, .green)
    }

    func testInvalidThemeMessageNamesTheValueAndListsAllTwelveThemes() {
        let message = String(localized: DeepsiIntentError.invalidColorTheme("chartreuse").localizedStringResource)
        XCTAssertTrue(message.contains("\"chartreuse\""), message)
        for theme in DepthColorTheme.allCases {
            XCTAssertTrue(message.contains(theme.rawValue), "message must list \(theme.rawValue): \(message)")
        }
        XCTAssertEqual(DepthColorTheme.allCases.count, 12)
    }

    func testEveryIntentErrorHasAMessage() {
        let errors: [DeepsiIntentError] = [.noFrames, .invalidImage, .invalidAudio, .videoWriteFailed,
                                           .photosNotAuthorized, .noCaptures, .invalidColorTheme("x")]
        let messages = errors.map { String(localized: $0.localizedStringResource) }
        XCTAssertFalse(messages.contains { $0.isEmpty })
        XCTAssertEqual(Set(messages).count, errors.count, "each failure explains itself differently")
    }

    func testAppShortcutsProviderExposesOneShortcut() {
        XCTAssertEqual(DeepsiShortcuts.appShortcuts.count, 1)
    }
}
