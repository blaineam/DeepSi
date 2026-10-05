//
//  ContentViewUITests.swift
//  DeepsiUITests
//
//  The main capture screen, launched in the hermetic screenshot mode
//  (-DeepsiScreenshotMode 1): no AVCaptureSession, so no "Incompatible
//  Device" alert in the simulator, and the depth view renders a real
//  fixture capture. Controls are found by accessibility identifier.
//

import XCTest

enum DeepsiUITestLaunch {
    /// docs/screenshot-fixtures in this checkout (the simulator shares the
    /// host filesystem).
    static var fixturesPath: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/screenshot-fixtures").path
    }

    static var fixturesAvailable: Bool {
        FileManager.default.fileExists(atPath: fixturesPath + "/frame-01.png")
    }

    static func app(scene: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-DeepsiScreenshotMode", "1",
            "-DeepsiScreenshotScene", scene,
            "-DeepsiScreenshotFixtures", fixturesPath,
        ]
        return app
    }
}

extension XCTestCase {
    /// Waits (no sleeping) until `predicate` holds for `object`.
    func waitUntil(_ format: String, _ object: Any, timeout: TimeInterval = 10,
                   file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(NSPredicate(format: format), object, timeout: timeout, file: file, line: line)
    }

    func waitUntil(_ predicate: NSPredicate, _ object: Any, timeout: TimeInterval = 10,
                   file: StaticString = #filePath, line: UInt = #line) {
        let exp = XCTNSPredicateExpectation(predicate: predicate, object: object)
        let result = XCTWaiter().wait(for: [exp], timeout: timeout)
        XCTAssertEqual(result, .completed, "timed out waiting for \(predicate)", file: file, line: line)
    }

    /// Dismisses a system permission alert (e.g. microphone) if one shows.
    func dismissSystemAlertIfPresent(timeout: TimeInterval = 3) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: timeout) {
            // First button is the deny choice ("Don't Allow").
            alert.buttons.element(boundBy: 0).tap()
        }
    }
}

final class ContentViewUITests: XCTestCase {

    var app: XCUIApplication!

    private let controlIDs = ["ShutterButton", "GalleryButton", "CameraToggleButton", "AboutButton"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = DeepsiUITestLaunch.app(scene: "live-blue")
        app.launch()
        XCTAssertTrue(app.buttons["ShutterButton"].waitForExistence(timeout: 15), "main screen must load")
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app = nil
    }

    private func frame(_ id: String) -> CGRect { app.buttons[id].frame }

    private func assertAllControlsHittable(file: StaticString = #filePath, line: UInt = #line) {
        for id in controlIDs {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(id) missing", file: file, line: line)
            waitUntil("hittable == true", button, file: file, line: line)
        }
    }

    // MARK: - Layouts

    func testScreenshotModeShowsNoIncompatibleDeviceAlert() {
        XCTAssertEqual(app.alerts.count, 0, "screenshot mode must never start AVCapture")
    }

    func testPortraitControlsAreHittableAndInOneBottomRow() {
        assertAllControlsHittable()
        let gallery = frame("GalleryButton"), shutter = frame("ShutterButton"), toggle = frame("CameraToggleButton")
        XCTAssertEqual(gallery.midY, shutter.midY, accuracy: 2)
        XCTAssertEqual(toggle.midY, shutter.midY, accuracy: 2)
        XCTAssertLessThan(gallery.midX, shutter.midX, "gallery left of shutter")
        XCTAssertLessThan(shutter.midX, toggle.midX, "toggle right of shutter")
        XCTAssertGreaterThan(shutter.width, gallery.width, "shutter is the large control")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(shutter.midY, window.midY, "controls sit at the bottom")
    }

    private func rotate(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        // Wait for the landscape layout: the three controls form one column.
        let gallery = app.buttons["GalleryButton"]
        waitUntil("exists == true", gallery)
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, abs(frame("GalleryButton").midX - frame("ShutterButton").midX) > 2 {
            _ = app.buttons["ShutterButton"].waitForExistence(timeout: 0.2)
        }
    }

    func testLandscapeLeftControlsAreHittableAndStackedInAColumn() {
        rotate(.landscapeLeft)
        assertAllControlsHittable()
        let gallery = frame("GalleryButton"), shutter = frame("ShutterButton"), toggle = frame("CameraToggleButton")
        XCTAssertEqual(gallery.midX, shutter.midX, accuracy: 2)
        XCTAssertEqual(toggle.midX, shutter.midX, accuracy: 2)
        XCTAssertTrue((gallery.midY < shutter.midY && shutter.midY < toggle.midY) ||
                      (toggle.midY < shutter.midY && shutter.midY < gallery.midY),
                      "shutter sits between gallery and camera toggle")
    }

    func testLandscapeRightControlsAreHittableAndStackedInAColumn() {
        rotate(.landscapeRight)
        assertAllControlsHittable()
        let gallery = frame("GalleryButton"), shutter = frame("ShutterButton"), toggle = frame("CameraToggleButton")
        XCTAssertEqual(gallery.midX, shutter.midX, accuracy: 2)
        XCTAssertEqual(toggle.midX, shutter.midX, accuracy: 2)
    }

    func testRotationRoundTripRestoresPortraitRow() {
        rotate(.landscapeLeft)
        XCUIDevice.shared.orientation = .portrait
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, abs(frame("GalleryButton").midY - frame("ShutterButton").midY) > 2 {
            _ = app.buttons["ShutterButton"].waitForExistence(timeout: 0.2)
        }
        XCTAssertEqual(frame("GalleryButton").midY, frame("ShutterButton").midY, accuracy: 2)
        assertAllControlsHittable()
    }

    // MARK: - Sheets

    func testAboutSheetShowsVersionAndDoneDismisses() {
        app.buttons["AboutButton"].tap()
        let bar = app.navigationBars["About DeepSi"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "About sheet title")

        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch
        var scrolls = 0
        while !version.exists && scrolls < 6 {
            app.swipeUp()
            scrolls += 1
        }
        XCTAssertTrue(version.waitForExistence(timeout: 5), "About must show the app version")
        XCTAssertNotNil(version.label.range(of: #"\d+\.\d+"#, options: .regularExpression),
                        "version row carries a version number: \(version.label)")

        bar.buttons["Done"].tap()
        waitUntil("exists == false", bar)
        waitUntil("hittable == true", app.buttons["AboutButton"])
    }

    func testGalleryButtonOpensGalleryAndDoneDismisses() {
        app.buttons["GalleryButton"].tap()
        let bar = app.navigationBars["DeepSi Gallery"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        bar.buttons["Done"].tap()
        waitUntil("exists == false", bar)
        waitUntil("hittable == true", app.buttons["ShutterButton"])
    }

    // MARK: - Theme swipes

    func testSwipesCycleTheColorThemeWithWraparoundOrder() throws {
        let depth = app.images["DepthImage"]
        guard depth.waitForExistence(timeout: 10) else {
            return XCTFail("depth view not exposed in screenshot mode")
        }
        XCTAssertEqual(depth.value as? String, "blue", "live-blue scene starts on blue")

        depth.swipeLeft()   // finger moves left -> next theme
        waitUntil("value == 'purple'", depth)

        depth.swipeRight()  // finger moves right -> previous theme
        waitUntil("value == 'blue'", depth)

        depth.swipeRight()
        waitUntil("value == 'cyan'", depth)
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testVerticalSwipeDoesNotChangeTheme() {
        let depth = app.images["DepthImage"]
        XCTAssertTrue(depth.waitForExistence(timeout: 10))
        let before = depth.value as? String
        depth.swipeUp()
        depth.swipeDown()
        XCTAssertEqual(depth.value as? String, before)
    }

    // MARK: - Shutter / camera

    func testLongPressStartsRecordingAndTapStopsIt() {
        let shutter = app.buttons["ShutterButton"]
        let idleLabel = shutter.label
        XCTAssertFalse(idleLabel.isEmpty)

        shutter.press(forDuration: 0.8)
        dismissSystemAlertIfPresent()
        waitUntil(NSPredicate(format: "label != %@", idleLabel), shutter)
        let recordingLabel = shutter.label
        XCTAssertNotEqual(recordingLabel, idleLabel, "long press switches the shutter to its stop icon")

        shutter.tap()
        waitUntil(NSPredicate(format: "label == %@", idleLabel), shutter)
        XCTAssertEqual(app.alerts.count, 0)
    }

    func testCameraToggleDoesNotStartCaptureInScreenshotMode() {
        app.buttons["CameraToggleButton"].tap()
        app.buttons["CameraToggleButton"].tap()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2),
                       "toggling must not surface the hardware alert in screenshot mode")
        assertAllControlsHittable()
    }
}
