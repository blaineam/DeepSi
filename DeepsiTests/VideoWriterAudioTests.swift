//
//  VideoWriterAudioTests.swift
//  DeepsiTests
//
//  End-to-end VideoWriter composition WITH an audio track (the recording
//  path: depth frames + mic m4a), and the real DeepsiVideoComposer used by
//  the Make Video intent. Audio is synthesized hermetically (a sine wave
//  written as AAC to the temp dir).
//

import XCTest
import AVFoundation
@testable import Deepsi

final class VideoWriterAudioTests: XCTestCase {

    private var cleanup: [URL] = []

    override func tearDown() {
        cleanup.forEach { try? FileManager.default.removeItem(at: $0) }
        cleanup = []
        super.tearDown()
    }

    // MARK: - Fixtures

    /// A 440 Hz stereo AAC .m4a of `seconds` length.
    private func makeSineM4A(seconds: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sine-\(UUID().uuidString).m4a")
        cleanup.append(url)
        let sampleRate = 44_100.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128_000,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = file.processingFormat
        let frames = AVAudioFrameCount(seconds * sampleRate)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        for channel in 0..<Int(format.channelCount) {
            let samples = buffer.floatChannelData![channel]
            for i in 0..<Int(frames) {
                samples[i] = 0.4 * sinf(2 * .pi * 440 * Float(i) / Float(sampleRate))
            }
        }
        try file.write(from: buffer)
        file.close()
        return url
    }

    private func frame(_ color: UIColor, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func frames(count: Int, fps: Int32, size: CGSize) -> [[String: Any]] {
        (0..<count).map { i in
            ["image": frame(UIColor(hue: CGFloat(i) / CGFloat(count), saturation: 1, brightness: 1, alpha: 1), size: size),
             "time": CMTime(value: CMTimeValue(i), timescale: fps)]
        }
    }

    private func write(_ writer: VideoWriter = VideoWriter(), frames: [[String: Any]], fps: Int, size: CGSize,
                       audio: URL?) async -> (URL?, Error?) {
        let exp = expectation(description: "saveVideo completes")
        var result: (URL?, Error?) = (nil, nil)
        writer.saveVideo(imageArray: frames, fps: fps, size: size, audio: audio) { url, error in
            result = (url, error)
            exp.fulfill()
        }
        await fulfillment(of: [exp], timeout: 60)
        if let url = result.0 { cleanup.append(url) }
        return result
    }

    private func duration(of track: AVAssetTrack) async throws -> Double {
        try await track.load(.timeRange).duration.seconds
    }

    /// Presentation times of every sample in the file's video track.
    private func videoSampleTimes(_ url: URL) async throws -> [Double] {
        let asset = AVURLAsset(url: url)
        let trackCandidates = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(trackCandidates.first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() {
            if CMSampleBufferGetNumSamples(sample) > 0 {
                times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
            }
        }
        return times.sorted()
    }

    // MARK: - Audio mux

    func testVideoWithMatchingAudio_hasOneVideoAndOneAudioTrack() async throws {
        let audio = try makeSineM4A(seconds: 1.0)
        let size = CGSize(width: 64, height: 64)
        let (url, error) = await write(frames: frames(count: 30, fps: 30, size: size), fps: 30, size: size, audio: audio)
        XCTAssertNil(error)
        let output = try XCTUnwrap(url)

        let asset = AVURLAsset(url: output)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(videoTracks.count, 1)
        XCTAssertEqual(audioTracks.count, 1, "the mic audio must be muxed in")

        let videoSeconds = try await duration(of: videoTracks[0])
        let audioSeconds = try await duration(of: audioTracks[0])
        XCTAssertEqual(videoSeconds, 1.0, accuracy: 0.1)
        XCTAssertEqual(audioSeconds, 1.0, accuracy: 0.1, "the whole recording's audio is kept")
        let times = try await videoSampleTimes(output)
        XCTAssertEqual(times.count, 30, "no frame may be dropped when audio is muxed")
    }

    func testAudioIsTranscodedToStereoAAC() async throws {
        let audio = try makeSineM4A(seconds: 0.5)
        let size = CGSize(width: 32, height: 32)
        let (url, _) = await write(frames: frames(count: 15, fps: 30, size: size), fps: 30, size: size, audio: audio)
        let asset = AVURLAsset(url: try XCTUnwrap(url))
        let trackCandidates = try await asset.loadTracks(withMediaType: .audio)
        let track = try XCTUnwrap(trackCandidates.first)
        let descriptions = try await track.load(.formatDescriptions)
        let asbd = try XCTUnwrap(descriptions.first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee })
        XCTAssertEqual(asbd.mFormatID, kAudioFormatMPEG4AAC)
        XCTAssertEqual(asbd.mChannelsPerFrame, 2)
        XCTAssertEqual(asbd.mSampleRate, 44_100)
    }

    func testShorterAudioDoesNotTruncateVideo() async throws {
        let audio = try makeSineM4A(seconds: 0.3)
        let size = CGSize(width: 32, height: 32)
        let (url, error) = await write(frames: frames(count: 30, fps: 30, size: size), fps: 30, size: size, audio: audio)
        XCTAssertNil(error)
        let output = try XCTUnwrap(url)
        let times = try await videoSampleTimes(output)
        XCTAssertEqual(times.count, 30)
        XCTAssertEqual(times.last ?? 0, 29.0 / 30.0, accuracy: 0.01)
        let audioTrackCandidates = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
        let audioTrack = try XCTUnwrap(audioTrackCandidates.first)
        let audioSeconds = try await duration(of: audioTrack)
        XCTAssertEqual(audioSeconds, 0.3, accuracy: 0.1)
    }

    func testLongerAudioKeepsEveryVideoFrame() async throws {
        let audio = try makeSineM4A(seconds: 2.0)
        let size = CGSize(width: 32, height: 32)
        let (url, error) = await write(frames: frames(count: 10, fps: 30, size: size), fps: 30, size: size, audio: audio)
        XCTAssertNil(error)
        let times = try await videoSampleTimes(try XCTUnwrap(url))
        XCTAssertEqual(times.count, 10)
    }

    func testMissingAudioFile_failsWithErrorAndNoURL() async {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).m4a")
        let size = CGSize(width: 32, height: 32)
        let (url, error) = await write(frames: frames(count: 5, fps: 30, size: size), fps: 30, size: size, audio: missing)
        XCTAssertNil(url)
        XCTAssertNotNil(error, "an unreadable audio file must surface an error, not a silent video")
    }

    func testAudioFileWithoutAudioTrack_failsWithError() async throws {
        let garbage = FileManager.default.temporaryDirectory.appendingPathComponent("garbage-\(UUID().uuidString).m4a")
        cleanup.append(garbage)
        try Data((0..<512).map { UInt8($0 % 251) }).write(to: garbage)
        let size = CGSize(width: 32, height: 32)
        let (url, error) = await write(frames: frames(count: 5, fps: 30, size: size), fps: 30, size: size, audio: garbage)
        XCTAssertNil(url)
        XCTAssertNotNil(error)
    }

    func testWriterIsReusableAcrossAudioAndSilentRecordings() async throws {
        let writer = VideoWriter()
        let size = CGSize(width: 32, height: 32)
        let audio = try makeSineM4A(seconds: 0.5)
        let first = await write(writer, frames: frames(count: 15, fps: 30, size: size), fps: 30, size: size, audio: audio)
        let second = await write(writer, frames: frames(count: 15, fps: 30, size: size), fps: 30, size: size, audio: nil)
        XCTAssertNotNil(first.0)
        let secondURL = try XCTUnwrap(second.0)
        let audioTracks = try await AVURLAsset(url: secondURL).loadTracks(withMediaType: .audio)
        XCTAssertTrue(audioTracks.isEmpty, "a later silent recording must not inherit the previous audio")
    }

    // MARK: - DeepsiVideoComposer (the Make Video intent's real pipeline)

    private func compose(count: Int, fps: Int) async throws -> URL {
        let size = CGSize(width: 32, height: 32)
        let images = (0..<count).map { frame(UIColor(white: CGFloat($0) / CGFloat(max(count, 1)), alpha: 1), size: size) }
        let url = try await DeepsiVideoComposer().makeVideo(frames: images, fps: fps, size: size, audio: nil)
        cleanup.append(url)
        return url
    }

    func testComposerSpacesFramesAtTheRequestedRate() async throws {
        for (count, fps) in [(3, 1), (7, 7), (24, 120)] {
            let url = try await compose(count: count, fps: fps)
            let times = try await videoSampleTimes(url)
            XCTAssertEqual(times.count, count, "fps \(fps): every frame is kept")
            for (index, time) in times.enumerated() {
                XCTAssertEqual(time, Double(index) / Double(fps), accuracy: 2.0 / 600.0,
                               "fps \(fps): frame \(index) PTS")
            }
        }
    }

    func testComposerOutputIsAnMP4WithTheRequestedDimensions() async throws {
        let url = try await compose(count: 4, fps: 30)
        XCTAssertEqual(url.pathExtension, "mp4")
        let trackCandidates = try await AVURLAsset(url: url).loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(trackCandidates.first)
        let natural = try await track.load(.naturalSize)
        XCTAssertEqual(natural, CGSize(width: 32, height: 32))
    }

    func testComposerWithNoFramesThrowsNoFrames() async {
        do {
            _ = try await DeepsiVideoComposer().makeVideo(frames: [], fps: 30, size: CGSize(width: 8, height: 8), audio: nil)
            XCTFail("expected noFrames")
        } catch DeepsiIntentError.noFrames {
        } catch {
            XCTFail("wrong error \(error)")
        }
    }

    func testComposerWithAudioMuxesIt() async throws {
        let audio = try makeSineM4A(seconds: 0.5)
        let size = CGSize(width: 32, height: 32)
        let url = try await DeepsiVideoComposer().makeVideo(frames: [frame(.red, size: size), frame(.blue, size: size)],
                                                             fps: 4, size: size, audio: audio)
        cleanup.append(url)
        let audioTracks = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
        XCTAssertEqual(audioTracks.count, 1)
    }

    func testComposerSurfacesAudioFailureAsAnError() async {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString).m4a")
        let size = CGSize(width: 16, height: 16)
        do {
            _ = try await DeepsiVideoComposer().makeVideo(frames: [frame(.red, size: size)], fps: 30, size: size, audio: missing)
            XCTFail("expected an error")
        } catch {
            // any error is acceptable; it must not hang or return a URL
        }
    }
}
