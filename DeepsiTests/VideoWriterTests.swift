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
}
