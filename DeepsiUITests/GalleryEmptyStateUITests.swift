//
//  GalleryEmptyStateUITests.swift
//  DeepsiUITests
//
//  The gallery with nothing in the DeepSi album — also what a missing album
//  or denied Photos access shows. UI-test mode's -DeepsiUITestGallery empty
//  serves an empty mock album (no PHPhotoLibrary call).
//

import XCTest

final class GalleryEmptyStateUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = DeepsiUITestLaunch.app(scene: "gallery", gallery: "empty")
        app.launch()
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    func testEmptyAlbumShowsEmptyStateCopyAndDoneDismisses() {
        let bar = app.navigationBars["DeepSi Gallery"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        let empty = app.descendants(matching: .any)["GalleryEmptyState"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "an empty album shows the empty state")
        XCTAssertTrue(app.staticTexts["No photos in DeepSi album"].exists)
        XCTAssertTrue(app.staticTexts["Capture some depth photos to see them here"].exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "GalleryItem").count, 0)
        XCTAssertFalse(app.descendants(matching: .any)["GalleryGrid"].exists, "no grid for an empty album")
        XCTAssertFalse(app.descendants(matching: .any)["GalleryLoading"].exists, "loading has finished")

        app.buttons["GalleryDoneButton"].tap()
        waitUntil("exists == false", bar)
        waitUntil("hittable == true", app.buttons["ShutterButton"])
    }
}
