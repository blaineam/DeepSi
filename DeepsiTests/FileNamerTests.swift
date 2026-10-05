//
//  FileNamerTests.swift
//  DeepsiTests
//
//  Tests for FileNamer utility class
//

import XCTest
@testable import Deepsi

final class FileNamerTests: XCTestCase {

    var fileNamer: FileNamer!

    override func setUp() {
        super.setUp()
        fileNamer = FileNamer()
    }

    override func tearDown() {
        fileNamer = nil
        super.tearDown()
    }

    // MARK: - Filename Format Tests

    func testNewFilenamePrefixFormat() {
        let url = fileNamer.new(name: "Test", ext: "mp4")
        let filename = url.lastPathComponent

        XCTAssertTrue(filename.hasPrefix("DEEPSI-Test-"), "Filename should start with 'DEEPSI-Test-'")
    }

    func testNewFilenameExtension() {
        let mp4URL = fileNamer.new(name: "Video", ext: "mp4")
        XCTAssertEqual(mp4URL.pathExtension, "mp4")

        let m4aURL = fileNamer.new(name: "Audio", ext: "m4a")
        XCTAssertEqual(m4aURL.pathExtension, "m4a")

        let pngURL = fileNamer.new(name: "Image", ext: "png")
        XCTAssertEqual(pngURL.pathExtension, "png")
    }

    func testNewFilenameContainsName() {
        let url = fileNamer.new(name: "CustomName", ext: "txt")
        let filename = url.lastPathComponent

        XCTAssertTrue(filename.contains("CustomName"), "Filename should contain the provided name")
    }

    func testNewFilenameContainsTimestamp() {
        let url = fileNamer.new(name: "Test", ext: "mp4")
        let filename = url.lastPathComponent

        // Timestamp should be ISO8601 format with colons replaced by dashes
        // Example: 2023-05-22T10-30-45Z
        let regex = try! NSRegularExpression(pattern: "\\d{4}-\\d{2}-\\d{2}T\\d{2}-\\d{2}-\\d{2}", options: [])
        let range = NSRange(filename.startIndex..., in: filename)
        let matches = regex.numberOfMatches(in: filename, options: [], range: range)

        XCTAssertGreaterThan(matches, 0, "Filename should contain ISO8601 timestamp")
    }

    // MARK: - Directory Tests

    func testNewFilenameDefaultsToTemporaryDirectory() {
        let url = fileNamer.new(name: "Test", ext: "mp4")
        let tempDir = FileManager.default.temporaryDirectory.path

        XCTAssertTrue(url.path.hasPrefix(tempDir), "Default should use temporary directory")
    }

    func testNewFilenameDocumentsDirectory() {
        let url = fileNamer.new(name: "Test", ext: "mp4", documents: true)
        let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path

        XCTAssertTrue(url.path.hasPrefix(documentsDir), "With documents: true should use documents directory")
    }

    func testNewFilenameTemporaryDirectoryExplicit() {
        let url = fileNamer.new(name: "Test", ext: "mp4", documents: false)
        let tempDir = FileManager.default.temporaryDirectory.path

        XCTAssertTrue(url.path.hasPrefix(tempDir), "With documents: false should use temporary directory")
    }

    // MARK: - Uniqueness Tests

    func testMultipleFilenamesAreUnique() {
        let url1 = fileNamer.new(name: "Test", ext: "mp4")

        // Small delay to ensure different timestamp
        Thread.sleep(forTimeInterval: 1.1)

        let url2 = fileNamer.new(name: "Test", ext: "mp4")

        XCTAssertNotEqual(url1.lastPathComponent, url2.lastPathComponent, "Filenames should be unique across calls")
    }

    // MARK: - Edge Cases

    func testEmptyName() {
        let url = fileNamer.new(name: "", ext: "mp4")
        let filename = url.lastPathComponent

        XCTAssertTrue(filename.hasPrefix("DEEPSI--"), "Empty name should still create valid filename")
        XCTAssertEqual(url.pathExtension, "mp4")
    }

    func testSpecialCharactersInName() {
        let url = fileNamer.new(name: "Test_File-Name", ext: "mp4")
        let filename = url.lastPathComponent

        XCTAssertTrue(filename.contains("Test_File-Name"))
    }

    func testURLIsValid() {
        let url = fileNamer.new(name: "Test", ext: "mp4")

        XCTAssertTrue(url.isFileURL, "Should return a file URL")
        XCTAssertFalse(url.lastPathComponent.isEmpty, "Filename should not be empty")
    }

    func testSameSecondNameDoesNotReuseAnExistingFile() throws {
        let first = fileNamer.new(name: "Collide", ext: "mp4")
        try Data([1]).write(to: first)
        defer { try? FileManager.default.removeItem(at: first) }

        let second = fileNamer.new(name: "Collide", ext: "mp4")

        XCTAssertNotEqual(second, first, "a file already at the path must never be targeted again")
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.path))
        XCTAssertTrue(second.lastPathComponent.hasPrefix("DEEPSI-Collide-"))
        XCTAssertEqual(second.pathExtension, "mp4")
    }
}
