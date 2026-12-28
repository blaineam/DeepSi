//
//  CaptureFlowUITests.swift
//  DeepsiUITests
//
//  End-to-end capture flows in UI-test mode: a shutter tap saves the depth
//  still, a long-press records and a tap stops and saves the video (the real
//  VideoWriter, fed deterministic frames because the simulator has no depth
//  sensor). Saves land in the in-memory photo library and are counted on the
//  "CapturedCount" probe — no Photos prompt, nothing written to the
//  simulator's library. Theme swipes persist to a volatile defaults suite.
//

import XCTest

final class CaptureFlowUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(DeepsiUITestLaunch.fixturesAvailable,
                          "docs/screenshot-fixtures not reachable from the simulator")
        XCUIDevice.shared.orientation = .portrait
        app = DeepsiUITestLaunch.app(scene: "live-blue")
        app.launch()
        XCTAssertTrue(shutter.waitForExistence(timeout: 15), "main screen must load")
        XCTAssertTrue(captured.waitForExistence(timeout: 10), "UI-test probe must be exposed")
        XCTAssertEqual(captured.value as? String, "0", "a fresh launch has saved nothing")
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    private var shutter: XCUIElement { app.buttons["ShutterButton"] }
    private var captured: XCUIElement { probe("CapturedCount", in: app) }
    private var depth: XCUIElement { app.images["DepthImage"] }

    // MARK: - Photo

    func testEachShutterTapSavesOnePhoto() {
        // The second tap lands while the app is still busy with the first photo.
        for count in 1...2 {
            shutter.tap()
            waitUntil(NSPredicate { _, _ in
                self.captured.value as? String == "\(count)" || self.shutter.value as? String == "recording"
            }, captured)
            XCTAssertEqual(shutter.value as? String, "idle", "tap \(count) takes a photo, it does not start recording")
            XCTAssertEqual(captured.value as? String, "\(count)")
            XCTAssertEqual(app.alerts.count, 0, "no permission or error alert")
        }
        XCTAssertTrue(shutter.isHittable)
    }

    // MARK: - Video

    func testLongPressRecordsAndTapStopSavesVideo() {
        shutter.press(forDuration: 0.8)
        waitForValue("recording", of: shutter)
        XCTAssertEqual(captured.value as? String, "0", "nothing is saved while recording")

        shutter.tap()
        waitForValue("idle", of: shutter)
        // The video is composed by the real VideoWriter before it is saved.
        waitForValue("1", of: captured, timeout: 30)
        XCTAssertEqual(app.alerts.count, 0)
    }

    /// Letting go never ends the recording, however long the hold was: a short one, and one past the point where
    /// iPhone and iPad may stop counting a press as a tap.
    func testRecordingContinuesAfterLettingGo() {
        for (index, hold) in [0.5, 0.8, 1.2, 2.0].enumerated() {
            shutter.press(forDuration: hold)
            waitForValue("recording", of: shutter)
            // Long enough for a late tap to have stopped it.
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(shutter.value as? String, "recording", "a \(hold) s hold keeps recording after release")
            shutter.tap()
            waitForValue("idle", of: shutter)
            waitForValue("\(index + 1)", of: captured, timeout: 30)
        }
    }

    func testRecordingSurvivesRotation() {
        shutter.press(forDuration: 0.8)
        waitForValue("recording", of: shutter)

        XCUIDevice.shared.orientation = .landscapeLeft
        // Wait for the landscape column layout to take over.
        let gallery = app.buttons["GalleryButton"]
        waitUntil(NSPredicate { _, _ in
            abs(gallery.frame.midX - self.shutter.frame.midX) < 2
        }, gallery)
        XCTAssertEqual(shutter.value as? String, "recording", "rotation must not drop the recording state")

        shutter.tap()
        waitForValue("idle", of: shutter)
        waitForValue("1", of: captured, timeout: 30)
    }

    // MARK: - Themes

    func testThemeSwipeWrapsFullCycle() {
        XCTAssertTrue(depth.waitForExistence(timeout: 10))
        XCTAssertEqual(depth.value as? String, "blue")

        // Twelve themes: twelve "next" swipes come all the way round.
        let order = ["purple", "fill", "brown", "gray", "darkGray",
                     "red", "orange", "yellow", "green", "mint", "cyan", "blue"]
        for expected in order {
            depth.swipeLeft()
            waitForValue(expected, of: depth)
        }

        depth.swipeRight()
        waitForValue("cyan", of: depth)
    }

    /// Without a scene the depth view starts on the PERSISTED theme, so this
    /// sees whether a swipe leaked into the next launch: UI-test settings
    /// live in a volatile suite that is wiped at launch.
    func testThemeDoesNotLeakBetweenLaunches() {
        app.terminate()
        app = DeepsiUITestLaunch.app(scene: nil)
        app.launch()
        XCTAssertTrue(depth.waitForExistence(timeout: 15))
        XCTAssertEqual(depth.value as? String, "blue", "fresh volatile settings start on the default theme")
        depth.swipeLeft()
        waitForValue("purple", of: depth)

        app.terminate()
        app.launch()
        XCTAssertTrue(depth.waitForExistence(timeout: 15))
        XCTAssertEqual(depth.value as? String, "blue", "the swipe must not persist past the UI-test launch")
    }
}
