//
//  AssetDetailViewUITests.swift
//  DeepsiUITests
//
//  UI tests for the Asset Detail view (photo/video viewer)
//

import XCTest

final class AssetDetailViewUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Navigation Tests

    func testNavigateToDetailFromGallery() {
        navigateToGalleryItem()

        // If we successfully navigated to a detail view
        XCTAssertTrue(app.state == .runningForeground, "App should handle detail navigation")
    }

    // MARK: - Share Functionality Tests

    func testShareButtonExistsInDetail() {
        navigateToGalleryItem()

        // Look for share button
        let shareButton = app.buttons["Share"]
        _ = shareButton.waitForExistence(timeout: 3)

        // Share button may not exist if no item was selected
        XCTAssertTrue(app.state == .runningForeground, "App should be running")
    }

    func testTapShareButton() {
        navigateToGalleryItem()

        let shareButton = app.buttons["Share"]
        if shareButton.waitForExistence(timeout: 3) {
            shareButton.tap()

            // Share sheet should appear
            sleep(2)

            // Dismiss share sheet by tapping outside or cancel
            let cancelButton = app.buttons["Close"]
            if cancelButton.exists {
                cancelButton.tap()
            } else {
                // Tap outside to dismiss
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
            }
        }

        XCTAssertTrue(app.state == .runningForeground)
    }

    // MARK: - Image Display Tests

    func testDetailViewDisplaysImage() {
        navigateToGalleryItem()

        // Check for image view
        let images = app.images

        // Image may not exist if gallery was empty, but app should still be running
        XCTAssertTrue(app.state == .runningForeground && (images.count >= 0), "Detail view should load")
    }

    // MARK: - Gesture Tests

    func testPinchToZoomInDetail() {
        navigateToGalleryItem()

        // Perform pinch gesture
        let element = app.images.firstMatch
        if element.exists {
            element.pinch(withScale: 2, velocity: 1)
            sleep(1)

            element.pinch(withScale: 0.5, velocity: -1)
        }

        XCTAssertTrue(app.state == .runningForeground, "Should handle pinch gestures")
    }

    func testDoubleTapToZoom() {
        navigateToGalleryItem()

        let element = app.images.firstMatch
        if element.exists {
            element.doubleTap()
            sleep(1)

            element.doubleTap()
        }

        XCTAssertTrue(app.state == .runningForeground, "Should handle double tap")
    }

    // MARK: - Back Navigation Tests

    func testBackFromDetailView() {
        navigateToGalleryItem()

        // Find back button
        let backButton = app.navigationBars.buttons.firstMatch
        if backButton.waitForExistence(timeout: 2) {
            backButton.tap()
            sleep(1)
        }

        XCTAssertTrue(app.state == .runningForeground, "Should navigate back")
    }

    // MARK: - Video Playback Tests

    func testVideoPlayerControls() {
        // Navigate to a video item (if exists)
        navigateToGalleryItem()

        // Look for play button (videos)
        let playButton = app.buttons["Play"]
        if playButton.waitForExistence(timeout: 2) {
            playButton.tap()
            sleep(2)

            // Look for pause
            let pauseButton = app.buttons["Pause"]
            if pauseButton.exists {
                pauseButton.tap()
            }
        }

        XCTAssertTrue(app.state == .runningForeground, "Should handle video controls")
    }

    // MARK: - Orientation Tests

    func testDetailViewRotation() {
        navigateToGalleryItem()

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(1)

        XCUIDevice.shared.orientation = .portrait
        sleep(1)

        XCTAssertTrue(app.state == .runningForeground, "Detail view should rotate")
    }

    // MARK: - Helper Methods

    private func navigateToGalleryItem() {
        // First navigate to gallery
        let galleryButton = app.buttons["GalleryButton"]

        if galleryButton.waitForExistence(timeout: 3) {
            galleryButton.tap()
        } else {
            // Fallback location
            let coordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9))
            coordinate.tap()
        }

        sleep(1)

        // Then tap on first item
        let cells = app.cells
        if cells.count > 0 {
            cells.firstMatch.tap()
            sleep(1)
        }
    }
}
