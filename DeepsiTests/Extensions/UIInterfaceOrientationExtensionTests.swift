//
//  UIInterfaceOrientationExtensionTests.swift
//  DeepsiTests
//
//  Tests for UIInterfaceOrientation extension methods
//

import XCTest
import UIKit
@testable import Deepsi

final class UIInterfaceOrientationExtensionTests: XCTestCase {

    // MARK: - Rear Camera Tests

    func testPortraitRearCameraReturnsRight() {
        let orientation = UIInterfaceOrientation.portrait
        let exif = orientation.exifOrientation(isRearCamera: true)

        XCTAssertEqual(exif, .right, "Portrait rear camera should return .right")
    }

    func testPortraitUpsideDownRearCameraReturnsLeft() {
        let orientation = UIInterfaceOrientation.portraitUpsideDown
        let exif = orientation.exifOrientation(isRearCamera: true)

        XCTAssertEqual(exif, .left, "Portrait upside down rear camera should return .left")
    }

    func testLandscapeLeftRearCameraReturnsDown() {
        let orientation = UIInterfaceOrientation.landscapeLeft
        let exif = orientation.exifOrientation(isRearCamera: true)

        XCTAssertEqual(exif, .down, "Landscape left rear camera should return .down")
    }

    func testLandscapeRightRearCameraReturnsUp() {
        let orientation = UIInterfaceOrientation.landscapeRight
        let exif = orientation.exifOrientation(isRearCamera: true)

        XCTAssertEqual(exif, .up, "Landscape right rear camera should return .up")
    }

    func testUnknownRearCameraReturnsNil() {
        let orientation = UIInterfaceOrientation.unknown
        let exif = orientation.exifOrientation(isRearCamera: true)

        XCTAssertNil(exif, "Unknown orientation should return nil")
    }

    // MARK: - Front Camera Tests

    func testPortraitFrontCameraReturnsLeftMirrored() {
        let orientation = UIInterfaceOrientation.portrait
        let exif = orientation.exifOrientation(isRearCamera: false)

        XCTAssertEqual(exif, .leftMirrored, "Portrait front camera should return .leftMirrored")
    }

    func testPortraitUpsideDownFrontCameraReturnsRightMirrored() {
        let orientation = UIInterfaceOrientation.portraitUpsideDown
        let exif = orientation.exifOrientation(isRearCamera: false)

        XCTAssertEqual(exif, .rightMirrored, "Portrait upside down front camera should return .rightMirrored")
    }

    func testLandscapeLeftFrontCameraReturnsUpMirrored() {
        let orientation = UIInterfaceOrientation.landscapeLeft
        let exif = orientation.exifOrientation(isRearCamera: false)

        XCTAssertEqual(exif, .upMirrored, "Landscape left front camera should return .upMirrored")
    }

    func testLandscapeRightFrontCameraReturnsDownMirrored() {
        let orientation = UIInterfaceOrientation.landscapeRight
        let exif = orientation.exifOrientation(isRearCamera: false)

        XCTAssertEqual(exif, .downMirrored, "Landscape right front camera should return .downMirrored")
    }

    func testUnknownFrontCameraReturnsNil() {
        let orientation = UIInterfaceOrientation.unknown
        let exif = orientation.exifOrientation(isRearCamera: false)

        XCTAssertNil(exif, "Unknown orientation should return nil for front camera")
    }

    // MARK: - Default Parameter Tests

    func testDefaultParameterIsRearCamera() {
        let orientation = UIInterfaceOrientation.portrait

        // Call without parameter (should default to rear camera)
        let exifDefault = orientation.exifOrientation()
        let exifRear = orientation.exifOrientation(isRearCamera: true)

        XCTAssertEqual(exifDefault, exifRear, "Default should be rear camera")
        XCTAssertEqual(exifDefault, .right)
    }

    // MARK: - All Orientations Coverage

    func testAllOrientationsHaveMappingsForRearCamera() {
        let orientations: [UIInterfaceOrientation] = [
            .portrait,
            .portraitUpsideDown,
            .landscapeLeft,
            .landscapeRight
        ]

        for orientation in orientations {
            let exif = orientation.exifOrientation(isRearCamera: true)
            XCTAssertNotNil(exif, "Orientation \(orientation.rawValue) should have a mapping for rear camera")
        }
    }

    func testAllOrientationsHaveMappingsForFrontCamera() {
        let orientations: [UIInterfaceOrientation] = [
            .portrait,
            .portraitUpsideDown,
            .landscapeLeft,
            .landscapeRight
        ]

        for orientation in orientations {
            let exif = orientation.exifOrientation(isRearCamera: false)
            XCTAssertNotNil(exif, "Orientation \(orientation.rawValue) should have a mapping for front camera")
        }
    }

    // MARK: - Mirrored vs Non-Mirrored Tests

    func testFrontCameraAlwaysReturnsMirroredOrientations() {
        let orientations: [UIInterfaceOrientation] = [
            .portrait,
            .portraitUpsideDown,
            .landscapeLeft,
            .landscapeRight
        ]

        let mirroredOrientations: [CGImagePropertyOrientation] = [
            .leftMirrored,
            .rightMirrored,
            .upMirrored,
            .downMirrored
        ]

        for orientation in orientations {
            let exif = orientation.exifOrientation(isRearCamera: false)
            XCTAssertNotNil(exif)
            XCTAssertTrue(mirroredOrientations.contains(exif!), "Front camera should return mirrored orientation")
        }
    }

    func testRearCameraReturnsNonMirroredOrientations() {
        let orientations: [UIInterfaceOrientation] = [
            .portrait,
            .portraitUpsideDown,
            .landscapeLeft,
            .landscapeRight
        ]

        let nonMirroredOrientations: [CGImagePropertyOrientation] = [
            .up, .down, .left, .right
        ]

        for orientation in orientations {
            let exif = orientation.exifOrientation(isRearCamera: true)
            XCTAssertNotNil(exif)
            XCTAssertTrue(nonMirroredOrientations.contains(exif!), "Rear camera should return non-mirrored orientation")
        }
    }
}
