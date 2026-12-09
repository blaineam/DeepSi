//
//  VideoWriterTests.swift
//  DeepsiTests
//
//  Tests for VideoWriter class
//

import XCTest
import AVKit
import CoreMedia
@testable import Deepsi

final class VideoWriterTests: XCTestCase {

    var videoWriter: VideoWriter!

    override func setUp() {
        super.setUp()
        videoWriter = VideoWriter()
    }

    override func tearDown() {
        videoWriter = nil
        super.tearDown()
    }

    // MARK: - Initialization Tests

    func testInitialization() {
        XCTAssertNotNil(videoWriter, "VideoWriter should initialize")
    }

    func testInitialStateProperties() {
        XCTAssertNil(videoWriter.pixelBufferAdaptor, "Initial pixel buffer adaptor should be nil")
        XCTAssertNil(videoWriter.assetWriter, "Initial asset writer should be nil")
        XCTAssertNil(videoWriter.assetReader, "Initial asset reader should be nil")
        XCTAssertFalse(videoWriter.videoDone, "Initial videoDone should be false")
        XCTAssertFalse(videoWriter.audioDone, "Initial audioDone should be false")
        XCTAssertNil(videoWriter.audioUrl, "Initial audio URL should be nil")
    }

    func testFileNamerIsInitialized() {
        XCTAssertNotNil(videoWriter.fileNamer, "FileNamer should be initialized")
    }

    // MARK: - State Flag Tests

    func testVideoDoneFlagCanBeSet() {
        videoWriter.videoDone = true
        XCTAssertTrue(videoWriter.videoDone)

        videoWriter.videoDone = false
        XCTAssertFalse(videoWriter.videoDone)
    }

    func testAudioDoneFlagCanBeSet() {
        videoWriter.audioDone = true
        XCTAssertTrue(videoWriter.audioDone)

        videoWriter.audioDone = false
        XCTAssertFalse(videoWriter.audioDone)
    }

    func testAudioUrlCanBeSet() {
        let testURL = URL(fileURLWithPath: "/tmp/test.m4a")
        videoWriter.audioUrl = testURL

        XCTAssertEqual(videoWriter.audioUrl, testURL)
    }

    // MARK: - Empty Image Array Tests

    func testSaveVideoWithEmptyArrayFails() {
        let expectation = XCTestExpectation(description: "Save video completion")
        var resultURL: URL?
        var resultError: Error?

        videoWriter.saveVideo(
            imageArray: [],
            fps: 30,
            size: CGSize(width: 1920, height: 1080),
            audio: nil
        ) { url, error in
            resultURL = url
            resultError = error
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 5.0)

        // Empty array should cause an error or nil result
        XCTAssertTrue(resultURL == nil || resultError != nil,
                      "Empty image array should fail")
    }

    // MARK: - Frame Data Structure Tests

    func testFrameDictionaryStructure() {
        // Test that the expected frame structure matches what VideoWriter expects
        let testImage = createTestImage(size: CGSize(width: 100, height: 100))
        let testTime = CMTime(value: 0, timescale: 600)

        let frameDict: [String: Any] = [
            "image": testImage,
            "time": testTime
        ]

        XCTAssertNotNil(frameDict["image"] as? UIImage)
        XCTAssertNotNil(frameDict["time"] as? CMTime)
    }

    // MARK: - Size Validation Tests

    func testValidVideoSizes() {
        let validSizes: [CGSize] = [
            CGSize(width: 1920, height: 1080),
            CGSize(width: 1280, height: 720),
            CGSize(width: 640, height: 480),
            CGSize(width: 3840, height: 2160)
        ]

        for size in validSizes {
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertGreaterThan(size.height, 0)
        }
    }

    // MARK: - Multiple Instance Tests

    func testMultipleVideoWriterInstances() {
        let writer1 = VideoWriter()
        let writer2 = VideoWriter()

        XCTAssertNotNil(writer1)
        XCTAssertNotNil(writer2)

        // They should be independent instances
        writer1.videoDone = true
        XCTAssertFalse(writer2.videoDone, "Writers should be independent")
    }

    // MARK: - Reset State Tests

    func testStateCanBeReset() {
        videoWriter.videoDone = true
        videoWriter.audioDone = true
        videoWriter.audioUrl = URL(fileURLWithPath: "/tmp/test.m4a")

        // Reset
        videoWriter.videoDone = false
        videoWriter.audioDone = false
        videoWriter.audioUrl = nil

        XCTAssertFalse(videoWriter.videoDone)
        XCTAssertFalse(videoWriter.audioDone)
        XCTAssertNil(videoWriter.audioUrl)
    }

    // MARK: - Helper Methods

    private func createTestImage(size: CGSize) -> UIImage {
        UIGraphicsBeginImageContext(size)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(UIColor.red.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return image
    }

    private func makeFrames(count: Int, size: CGSize, startIndex: Int = 0, fps: Int32 = 30) -> [[String: Any]] {
        let image = createTestImage(size: size)
        return (startIndex..<(startIndex + count)).map { index in
            ["image": image, "time": CMTime(value: CMTimeValue(index), timescale: fps)]
        }
    }

    private func writeVideo(frames: [[String: Any]], size: CGSize, timeout: TimeInterval = 30,
                            file: StaticString = #filePath, line: UInt = #line) -> URL? {
        let exp = expectation(description: "video written")
        var writtenURL: URL?
        videoWriter.saveVideo(imageArray: frames, fps: 30, size: size, audio: nil) { url, error in
            XCTAssertNil(error, "Writing a small frame stack should not fail", file: file, line: line)
            writtenURL = url
            exp.fulfill()
        }
        wait(for: [exp], timeout: timeout)
        return writtenURL
    }

    // MARK: - End-to-end write tests (hermetic: sandbox tmp dir only, no permissions)

    /// The no-audio path: frames in → non-empty .mp4 out.
    func testSaveVideoWritesFileWithoutAudio() {
        let size = CGSize(width: 64, height: 64)
        guard let url = writeVideo(frames: makeFrames(count: 10, size: size), size: size) else {
            return XCTFail("saveVideo returned no URL")
        }
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(url.pathExtension, "mp4")
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertGreaterThan((attrs?[.size] as? Int) ?? 0, 0, "mp4 should not be empty")
    }

    /// A single frame is a degenerate but valid capture (duration 0).
    func testSaveVideoSingleFrameSucceeds() {
        let size = CGSize(width: 32, height: 32)
        guard let url = writeVideo(frames: makeFrames(count: 1, size: size), size: size) else {
            return XCTFail("saveVideo returned no URL")
        }
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// Timestamps are rebased to the first frame, so a stack whose capture
    /// times start well past zero must still write from t=0 without failing.
    func testSaveVideoRebasesNonZeroStartTimes() {
        let size = CGSize(width: 32, height: 32)
        guard let url = writeVideo(frames: makeFrames(count: 5, size: size, startIndex: 100), size: size) else {
            return XCTFail("saveVideo returned no URL")
        }
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    // MARK: - Frame order helpers (hermetic: synthetic frames, tmp dir only)

    private let orderTestSize = CGSize(width: 160, height: 120)
    private let orderTestFps = 30
    private let grayStep = 24 // distinct, H.264-quantization-safe gray levels

    /// A solid frame whose gray level encodes `digit` (sampled by the
    /// decoder assertions) with the digit also rendered large in the center
    /// for human inspection of failures.
    private func makeNumberedFrame(digit: Int, size: CGSize) -> UIImage {
        let gray = CGFloat(digit * grayStep) / 255.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: gray, green: gray, blue: gray, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let text = "\(digit)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: size.height * 0.4),
                .foregroundColor: digit * grayStep < 128 ? UIColor.white : UIColor.black,
            ]
            let textSize = text.size(withAttributes: attrs)
            text.draw(
                at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2),
                withAttributes: attrs
            )
        }
    }

    /// Frame dicts timed by ARRAY POSITION (like DeepsiVideoComposer), with a
    /// trailing repeat of the last frame so every asserted frame has a
    /// successor (the final sample's duration is container-dependent).
    private func makeOrderedFrames(digits: [Int]) -> [[String: Any]] {
        var sequence = digits
        if let last = digits.last { sequence.append(last) }
        return sequence.enumerated().map { index, digit in
            [
                "image": makeNumberedFrame(digit: digit, size: orderTestSize),
                "time": CMTime(value: CMTimeValue(Double(index) * 600.0 / Double(orderTestFps)), timescale: 600),
            ]
        }
    }

    /// Reads the gray level at a corner pixel (away from the centered digit).
    private func grayLevel(of cgImage: CGImage) -> Int {
        let width = cgImage.width
        let height = cgImage.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return Int(data[(8 * width + 8) * 4])
    }

    /// Decodes frame `0..<count` mid-frame with zero tolerance and maps each
    /// gray level back to its nearest encoded digit.
    private func decodeDigits(url: URL, count: Int) async throws -> [Int] {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let ticksPerFrame = 600.0 / Double(orderTestFps)
        var digits: [Int] = []
        for index in 0..<count {
            let time = CMTime(
                value: CMTimeValue(Double(index) * ticksPerFrame + ticksPerFrame / 2),
                timescale: 600
            )
            let (cgImage, _) = try await generator.image(at: time)
            let gray = grayLevel(of: cgImage)
            digits.append((gray + grayStep / 2) / grayStep)
        }
        return digits
    }

    private func assertComposedOrder(digits: [Int], file: StaticString = #filePath, line: UInt = #line) async throws {
        let exp = expectation(description: "video written")
        var writtenURL: URL?
        videoWriter.saveVideo(imageArray: makeOrderedFrames(digits: digits), fps: orderTestFps, size: orderTestSize, audio: nil) { url, error in
            XCTAssertNil(error, "Composition should not fail", file: file, line: line)
            writtenURL = url
            exp.fulfill()
        }
        await fulfillment(of: [exp], timeout: 30)
        guard let url = writtenURL else {
            return XCTFail("saveVideo returned no URL", file: file, line: line)
        }
        defer { try? FileManager.default.removeItem(at: url) }
        let decoded = try await decodeDigits(url: url, count: digits.count)
        XCTAssertEqual(decoded, digits, "Output frame sequence must exactly match the input order", file: file, line: line)
    }

    // MARK: - Frame order tests

    /// The composed video must play back numbered frames in input order.
    func testComposedVideoPreservesInputFrameOrder() async throws {
        try await assertComposedOrder(digits: [0, 1, 2, 3, 4, 5, 6, 7])
    }

    /// A shuffled input must come back in that SAME shuffled order — the
    /// writer must never re-sort or drop frames.
    func testComposedVideoPreservesShuffledInputOrder() async throws {
        try await assertComposedOrder(digits: [5, 2, 7, 0, 3, 6, 1, 4])
    }

    // MARK: - Quality settings tests

    /// Output dimensions must equal the source frame dimensions (no preset
    /// capping) and the average bitrate must scale with resolution and fps
    /// at >= 0.2 bits/pixel/frame.
    func testVideoOutputSettingsPreserveSourceDimensionsAndBitrate() throws {
        let size = CGSize(width: 1170, height: 2532)
        let fps = 60
        let settings = VideoWriter.videoOutputSettings(size: size, fps: fps)

        XCTAssertEqual(settings[AVVideoWidthKey] as? Int, 1170, "Width must equal the source width")
        XCTAssertEqual(settings[AVVideoHeightKey] as? Int, 2532, "Height must equal the source height")
        XCTAssertEqual((settings[AVVideoCodecKey] as? AVVideoCodecType), .h264)

        let compression = try XCTUnwrap(settings[AVVideoCompressionPropertiesKey] as? [String: Any], "Explicit compression properties are required")
        let bitrate = try XCTUnwrap(compression[AVVideoAverageBitRateKey] as? Int)
        let floor = Int(VideoWriter.bitsPerPixelPerFrame * 1170.0 * 2532.0 * Double(fps))
        XCTAssertGreaterThanOrEqual(bitrate, floor, "Bitrate must be >= 0.2 bits/pixel/frame")
        XCTAssertNotNil(settings[AVVideoColorPropertiesKey], "Color properties must be preserved explicitly")
    }

    /// Tiny frames still get the absolute bitrate floor.
    func testVideoOutputSettingsEnforceMinimumBitrate() throws {
        let settings = VideoWriter.videoOutputSettings(size: CGSize(width: 32, height: 32), fps: 30)
        let compression = try XCTUnwrap(settings[AVVideoCompressionPropertiesKey] as? [String: Any])
        XCTAssertEqual(compression[AVVideoAverageBitRateKey] as? Int, VideoWriter.minimumAverageBitRate)
    }

    /// Deterministic noise frame (LCG-seeded) — noise defeats intra/inter
    /// prediction, so an under-budget bitrate would shrink the file badly.
    private func makeNoiseImage(size: CGSize, seed: UInt64) -> UIImage {
        var state = seed
        let width = Int(size.width)
        let height = Int(size.height)
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in 0..<(width * height) {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            bytes[pixel * 4] = UInt8(truncatingIfNeeded: state >> 33)
            bytes[pixel * 4 + 1] = UInt8(truncatingIfNeeded: state >> 41)
            bytes[pixel * 4 + 2] = UInt8(truncatingIfNeeded: state >> 49)
        }
        let context = CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        return UIImage(cgImage: context.makeImage()!)
    }

    /// End-to-end quality floor: a 1-second noise clip must produce a file
    /// at least ~40 KB (the writer budgets >= 1 Mbps), and the encoded track
    /// must keep the exact source dimensions.
    func testComposedVideoFileSizeAndDimensionsMeetQualityFloor() async throws {
        let size = CGSize(width: 160, height: 120)
        let fps = 30
        let frameCount = 30
        let frames: [[String: Any]] = (0..<frameCount).map { index in
            [
                "image": makeNoiseImage(size: size, seed: UInt64(index) &+ 1),
                "time": CMTime(value: CMTimeValue(Double(index) * 600.0 / Double(fps)), timescale: 600),
            ]
        }

        let exp = expectation(description: "video written")
        var writtenURL: URL?
        videoWriter.saveVideo(imageArray: frames, fps: fps, size: size, audio: nil) { url, error in
            XCTAssertNil(error, "Composition should not fail")
            writtenURL = url
            exp.fulfill()
        }
        await fulfillment(of: [exp], timeout: 30)
        let url = try XCTUnwrap(writtenURL, "saveVideo returned no URL")
        defer { try? FileManager.default.removeItem(at: url) }

        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = try XCTUnwrap(attrs[.size] as? Int)
        XCTAssertGreaterThanOrEqual(fileSize, 40_000, "1s of noise at >= 1 Mbps must not compress below the sanity floor")

        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let naturalSize = try await track.load(.naturalSize)
        XCTAssertEqual(naturalSize, size, "Encoded dimensions must equal the source frame dimensions")
    }

    // MARK: - Temp-file hygiene

    private func tempVideoFiles() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return Set(names.filter { $0.hasPrefix("DEEPSI-Video-") })
    }

    /// A failed composition must not leave a partial mp4 (user media) in tmp.
    func testFailedWriteLeavesNoPartialVideoBehind() {
        let before = tempVideoFiles()
        let exp = expectation(description: "write failed")
        // Frame 1 has no image: the writer aborts after the file was started.
        let frames: [[String: Any]] = [
            ["image": createTestImage(size: CGSize(width: 32, height: 32)), "time": CMTime(value: 0, timescale: 30)],
            ["time": CMTime(value: 1, timescale: 30)],
        ]
        videoWriter.saveVideo(imageArray: frames, fps: 30, size: CGSize(width: 32, height: 32), audio: nil) { url, error in
            XCTAssertNil(url)
            XCTAssertNotNil(error)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 30)
        XCTAssertEqual(tempVideoFiles().subtracting(before), [], "partial video left in the temp directory")
    }

    func testRemoveTemporaryMediaDeletesFilesAndToleratesNil() throws {
        let a = FileManager.default.temporaryDirectory.appendingPathComponent("rm-\(UUID().uuidString).mp4")
        let b = FileManager.default.temporaryDirectory.appendingPathComponent("rm-\(UUID().uuidString).m4a")
        try Data([1]).write(to: a)
        try Data([2]).write(to: b)
        DepthMapViewController.removeTemporaryMedia(a, nil, b)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: b.path))
    }
}
