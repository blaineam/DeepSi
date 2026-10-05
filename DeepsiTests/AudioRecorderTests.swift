//
//  AudioRecorderTests.swift
//  DeepsiTests
//
//  Tests for AudioRecorder class
//  Note: Tests focus on initialization and non-permission-dependent behavior
//

import XCTest
import AVFoundation
@testable import Deepsi

final class AudioRecorderTests: XCTestCase {

    var audioRecorder: AudioRecorder!

    override func setUp() {
        super.setUp()
        audioRecorder = AudioRecorder()
    }

    override func tearDown() {
        audioRecorder = nil
        super.tearDown()
    }

    // MARK: - Initialization Tests

    func testInitialization() {
        XCTAssertNotNil(audioRecorder, "AudioRecorder should initialize")
    }

    func testFileNamerIsInitialized() {
        XCTAssertNotNil(audioRecorder.fileNamer, "FileNamer should be initialized")
    }

    func testInitialAudioFilenameIsNil() {
        XCTAssertNil(audioRecorder.audioFilename, "Initial audio filename should be nil")
    }

    func testInitialRecordingSessionIsNil() {
        XCTAssertNil(audioRecorder.recordingSession, "Initial recording session should be nil")
    }

    func testInitialAudioRecorderIsNil() {
        XCTAssertNil(audioRecorder.audioRecorder, "Initial audio recorder should be nil")
    }

    // MARK: - Completion Handler Tests

    func testCompletionHandlerExists() {
        // The completion property should exist and be callable
        var completionCalled = false
        audioRecorder.completion = { _ in
            completionCalled = true
        }
        audioRecorder.completion(nil)

        XCTAssertTrue(completionCalled, "Completion handler should be callable")
    }

    func testCompletionHandlerReceivesURL() {
        var receivedURL: URL? = nil
        let testURL = URL(fileURLWithPath: "/tmp/test.m4a")

        audioRecorder.completion = { url in
            receivedURL = url
        }
        audioRecorder.completion(testURL)

        XCTAssertEqual(receivedURL, testURL, "Completion handler should receive the URL")
    }

    func testCompletionHandlerReceivesNil() {
        var receivedURL: URL? = URL(fileURLWithPath: "/tmp/initial.m4a")

        audioRecorder.completion = { url in
            receivedURL = url
        }
        audioRecorder.completion(nil)

        XCTAssertNil(receivedURL, "Completion handler should receive nil")
    }

    // MARK: - Stop Tests (without actual recording)

    func testStopWhenNotRecording() {
        let expectation = XCTestExpectation(description: "Stop completion called")
        var resultURL: URL? = URL(fileURLWithPath: "/tmp/placeholder.m4a")

        audioRecorder.stop { url in
            resultURL = url
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 1.0)
        XCTAssertNil(resultURL, "Stop when not recording should return nil URL")
    }

    // MARK: - Documents Directory Tests

    func testGetDocumentsDirectory() {
        let docsDir = audioRecorder.getDocumentsDirectory()

        XCTAssertTrue(docsDir.isFileURL, "Should return a file URL")
        XCTAssertTrue(docsDir.path.contains("Documents") || FileManager.default.fileExists(atPath: docsDir.path),
                      "Should return a valid documents directory path")
    }

    // MARK: - Delegate Protocol Conformance

    func testConformsToAVAudioRecorderDelegate() {
        // AudioRecorder conforms to AVAudioRecorderDelegate at compile time
        // This test verifies the instance exists and the type relationship is valid
        XCTAssertNotNil(audioRecorder as AVAudioRecorderDelegate?,
                        "AudioRecorder should conform to AVAudioRecorderDelegate")
    }

    // MARK: - Delegate -> completion

    /// An idle AVAudioRecorder to pass as the delegate's sender (never records).
    private func dummyRecorder(_ url: URL) -> AVAudioRecorder {
        try! AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 2,
        ])
    }

    func testFinishedSuccessfully_completesWithTheRecordedFile() {
        let file = URL(fileURLWithPath: "/tmp/DEEPSI-Audio-x.m4a")
        audioRecorder.audioFilename = file
        var received: URL?
        audioRecorder.completion = { received = $0 }

        audioRecorder.audioRecorderDidFinishRecording(dummyRecorder(file), successfully: true)

        XCTAssertEqual(received, file)
    }

    func testFinishedUnsuccessfully_completesWithNil() {
        let file = URL(fileURLWithPath: "/tmp/DEEPSI-Audio-y.m4a")
        audioRecorder.audioFilename = file
        var called = false
        var received: URL? = file
        audioRecorder.completion = { called = true; received = $0 }

        audioRecorder.audioRecorderDidFinishRecording(dummyRecorder(file), successfully: false)

        XCTAssertTrue(called, "completion must fire")
        XCTAssertNil(received, "a failed recording yields no file")
    }

    func testStopReplacesThePreviousCompletion() {
        var firstCalls = 0, secondCalls = 0
        audioRecorder.stop { _ in firstCalls += 1 }
        audioRecorder.stop { _ in secondCalls += 1 }
        XCTAssertEqual(firstCalls, 1)
        XCTAssertEqual(secondCalls, 1)

        // A late delegate callback goes only to the most recent stop().
        audioRecorder.audioFilename = URL(fileURLWithPath: "/tmp/z.m4a")
        audioRecorder.audioRecorderDidFinishRecording(dummyRecorder(URL(fileURLWithPath: "/tmp/z.m4a")), successfully: true)
        XCTAssertEqual(firstCalls, 1)
        XCTAssertEqual(secondCalls, 2)
    }
}
