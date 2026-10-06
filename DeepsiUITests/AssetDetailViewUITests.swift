//
//  AssetDetailViewUITests.swift
//  DeepsiUITests
//
//  The asset detail / share screen. Production drives it from a PHAsset,
//  which the simulator can't provide hermetically; in UI-test mode the mock
//  album's tiles open the SAME AssetDetailView over in-memory media — the
//  fixture still for a photo tile, the fixture depth video
//  (docs/screenshot-fixtures/DEEPSI-Video-*.mp4) for the video tile.
//  The share sheet is opened and closed, never used.
//
//  In the bare screenshot rig (no UI-test mode) the tiles stay inert, so a
//  screenshot capture can never open an (empty) detail sheet.
//

import XCTest

final class AssetDetailViewUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(DeepsiUITestLaunch.fixturesAvailable,
                          "docs/screenshot-fixtures not reachable from the simulator")
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    private var galleryBar: XCUIElement { app.navigationBars["DeepSi Gallery"] }
    private var shareButton: XCUIElement { app.buttons["AssetDetailShareButton"] }

    private func tile(_ index: Int) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "GalleryItem").element(boundBy: index)
    }

    /// Launches on the gallery and opens tile `index` (0 is the video).
    private func openTile(_ index: Int, uiTestMode: Bool = true) {
        app = DeepsiUITestLaunch.app(scene: "gallery", uiTestMode: uiTestMode)
        app.launch()
        XCTAssertTrue(galleryBar.waitForExistence(timeout: 15))
        waitUntil("count == 5", app.descendants(matching: .any).matching(identifier: "GalleryItem"), timeout: 15)
        tile(index).tap()
    }

    func testMockGalleryTilesDoNotOpenAnEmptyDetailSheet() {
        openTile(1, uiTestMode: false)
        XCTAssertFalse(shareButton.waitForExistence(timeout: 2),
                       "no detail sheet for mock captures in the bare screenshot rig")
        XCTAssertTrue(galleryBar.isHittable, "the gallery stays in front")
    }

    func testTappingPhotoTileOpensImageDetail() {
        openTile(1)
        XCTAssertTrue(app.images["AssetDetailImage"].waitForExistence(timeout: 10), "the full image shows")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        waitUntil("enabled == true", shareButton)
        XCTAssertFalse(app.descendants(matching: .any)["AssetDetailVideoPlayer"].exists, "a photo has no player")
    }

    func testTappingVideoTileOpensPlayer() {
        openTile(0)
        let player = app.descendants(matching: .any)["AssetDetailVideoPlayer"]
        XCTAssertTrue(player.waitForExistence(timeout: 10), "the video tile opens the player")
        XCTAssertFalse(app.images["AssetDetailImage"].exists, "a video has no still image")
        XCTAssertTrue(shareButton.waitForExistence(timeout: 5))
        waitUntil("enabled == true", shareButton)
    }

    func testShareButtonPresentsActivitySheetThatCloses() {
        openTile(2)
        XCTAssertTrue(shareButton.waitForExistence(timeout: 10))
        waitUntil("enabled == true", shareButton)
        shareButton.tap()

        let activity = app.otherElements["ActivityListView"]
        XCTAssertTrue(activity.waitForExistence(timeout: 15), "the system share sheet appears")
        // Close it — never pick a share target.
        let close = app.buttons.matching(NSPredicate(format: "identifier ==[c] 'Close' OR label ==[c] 'Close'")).firstMatch
        if close.waitForExistence(timeout: 3) {
            close.tap()
        } else {
            activity.swipeDown(velocity: .fast)
        }
        waitUntil("exists == false", activity, timeout: 15)
        waitUntil("hittable == true", shareButton)
        XCTAssertTrue(app.images["AssetDetailImage"].exists, "back on the detail")
    }

    func testDetailSwipeDownReturnsToGallery() {
        openTile(1)
        let image = app.images["AssetDetailImage"]
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        image.swipeDown(velocity: .fast)
        waitUntil("exists == false", image, timeout: 15)
        waitUntil("hittable == true", galleryBar.buttons["Done"])
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "GalleryItem").count, 5)
    }
}
