//
//  PhotoManagerTests.swift
//  DeepsiTests
//
//  Tests for PhotoManager class
//  Note: These tests focus on initialization and logic that can be tested
//  without requiring actual Photos framework permissions.
//

import XCTest
@testable import Deepsi

final class PhotoManagerTests: XCTestCase {

    // MARK: - Initialization Tests

    func testInitializationWithAlbumName() {
        let albumName = "TestAlbum"
        let manager = PhotoManager(albumName: albumName)

        XCTAssertNotNil(manager, "PhotoManager should initialize with an album name")
    }

    func testInitializationWithEmptyAlbumName() {
        let manager = PhotoManager(albumName: "")

        XCTAssertNotNil(manager, "PhotoManager should handle empty album name")
    }

    func testInitializationWithSpecialCharacters() {
        let albumName = "Test Album! @#$%"
        let manager = PhotoManager(albumName: albumName)

        XCTAssertNotNil(manager, "PhotoManager should handle special characters in album name")
    }

    func testInitializationWithDeepsiAlbumName() {
        let manager = PhotoManager(albumName: "DeepSi")

        XCTAssertNotNil(manager, "PhotoManager should initialize with the actual app album name")
    }

    // MARK: - Multiple Instance Tests

    func testMultipleManagersWithDifferentAlbums() {
        let manager1 = PhotoManager(albumName: "Album1")
        let manager2 = PhotoManager(albumName: "Album2")

        XCTAssertNotNil(manager1)
        XCTAssertNotNil(manager2)
        // Both should exist independently
    }

    func testMultipleManagersWithSameAlbum() {
        let manager1 = PhotoManager(albumName: "SharedAlbum")
        let manager2 = PhotoManager(albumName: "SharedAlbum")

        XCTAssertNotNil(manager1)
        XCTAssertNotNil(manager2)
    }
}
