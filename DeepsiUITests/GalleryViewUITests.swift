//
//  GalleryViewUITests.swift
//  DeepsiUITests
//
//  The gallery sheet, driven by screenshot mode's deterministic mock
//  "DeepSi album" (fixture captures; no PHPhotoLibrary, no TCC prompt).
//  The mock album is 5 captures, the first of them a video.
//

import XCTest

final class GalleryViewUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(DeepsiUITestLaunch.fixturesAvailable,
                          "docs/screenshot-fixtures not reachable from the simulator")
        XCUIDevice.shared.orientation = .portrait
        app = DeepsiUITestLaunch.app(scene: "gallery")
        app.launch()
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    private var bar: XCUIElement { app.navigationBars["DeepSi Gallery"] }
    private var items: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "GalleryItem") }
    private var badges: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "VideoBadge") }

    func testGallerySceneOpensTheGallerySheetAtLaunch() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        XCTAssertTrue(bar.buttons["Done"].exists)
    }

    func testGridShowsEveryCaptureOfTheAlbum() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        waitUntil("count == 5", items, timeout: 15)
        XCTAssertFalse(app.descendants(matching: .any)["GalleryEmptyState"].exists,
                       "a populated album must not show the empty state")
    }

    func testOnlyVideoCapturesCarryThePlayBadge() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        waitUntil("count == 5", items, timeout: 15)
        XCTAssertEqual(badges.count, 1, "exactly the one video in the album gets a play badge")
        let badge = badges.firstMatch.frame
        let first = items.element(boundBy: 0).frame
        XCTAssertTrue(first.insetBy(dx: -1, dy: -1).contains(CGPoint(x: badge.midX, y: badge.midY)),
                      "the badge sits on the first (video) tile")
    }

    /// Three across on a phone; an iPad fits more.
    func testGridFillsRowsNewestFirst() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        waitUntil("count == 5", items, timeout: 15)
        let frames = (0..<5).map { items.element(boundBy: $0).frame }
        XCTAssertEqual(frames[0].midY, frames[1].midY, accuracy: 2)
        XCTAssertEqual(frames[1].midY, frames[2].midY, accuracy: 2)
        XCTAssertLessThan(frames[0].midX, frames[1].midX)
        XCTAssertLessThan(frames[1].midX, frames[2].midX)
        if app.windows.firstMatch.frame.width < 600 {
            XCTAssertGreaterThan(frames[3].midY, frames[0].midY + 10, "4th capture wraps to a second row")
        }
    }

    func testFilterShowsOnlyVideosOrOnlyPhotos() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        waitUntil("count == 5", items, timeout: 15)
        app.buttons["Videos"].tap()
        waitUntil("count == 1", items)
        app.buttons["Photos"].tap()
        waitUntil("count == 4", items)
        XCTAssertEqual(badges.count, 0)
        app.buttons["All"].tap()
        waitUntil("count == 5", items)
    }

    func testDoneDismissesTheGalleryBackToCapture() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        bar.buttons["Done"].tap()
        waitUntil("exists == false", bar)
        waitUntil("hittable == true", app.buttons["ShutterButton"])
    }

    func testGalleryCanBeReopenedFromTheCaptureScreen() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        bar.buttons["Done"].tap()
        waitUntil("exists == false", bar)
        app.buttons["GalleryButton"].tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        waitUntil("count == 5", items, timeout: 15)
    }

    func testGalleryInLandscapeKeepsAllItemsReachable() {
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        XCUIDevice.shared.orientation = .landscapeLeft
        waitUntil("count == 5", items, timeout: 15)
        XCTAssertTrue(bar.buttons["Done"].isHittable)
    }
}
