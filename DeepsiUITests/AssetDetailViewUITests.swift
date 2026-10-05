//
//  AssetDetailViewUITests.swift
//  DeepsiUITests
//
//  The asset detail / share screen needs real PHAssets, which the
//  simulator can't provide hermetically, so its logic is covered at unit
//  level (DeepsiTests/ShareReadinessTests). What IS checkable here: the
//  screenshot-mode mock album is inert — tapping a tile never opens an
//  (empty) detail sheet over the gallery.
//

import XCTest

final class AssetDetailViewUITests: XCTestCase {

    func testMockGalleryTilesDoNotOpenAnEmptyDetailSheet() throws {
        try XCTSkipUnless(DeepsiUITestLaunch.fixturesAvailable,
                          "docs/screenshot-fixtures not reachable from the simulator")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = DeepsiUITestLaunch.app(scene: "gallery")
        app.launch()
        defer { app.terminate() }

        let bar = app.navigationBars["DeepSi Gallery"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        let tile = app.descendants(matching: .any).matching(identifier: "GalleryItem").element(boundBy: 1)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()

        XCTAssertFalse(app.navigationBars.element(boundBy: 1).waitForExistence(timeout: 2),
                       "no detail sheet (a second navigation bar) for mock captures")
        XCTAssertTrue(bar.isHittable, "the gallery stays in front")
    }
}
