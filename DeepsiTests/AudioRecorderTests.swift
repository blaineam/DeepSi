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
}
