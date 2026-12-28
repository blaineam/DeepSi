//
//  ContentViewUITests.swift
//  DeepsiUITests
//
//  The main capture screen, launched in the hermetic screenshot mode
//  (-DeepsiScreenshotMode 1): no AVCaptureSession, so no "Incompatible
//  Device" alert in the simulator, and the depth view renders a real
//  fixture capture. On top of it the DEBUG-only UI-test mode
//  (-DeepsiUITestMode 1, Deepsi/Utilities/UITestMode.swift) swaps in an
//  in-memory photo library, a silent microphone, volatile settings and an
//  openURL capture, so nothing leaves the app or prompts for permission.
//  Controls are found by accessibility identifier.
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

    /// - Parameters:
    ///   - uiTestMode: layer the hermetic UI-test mode over screenshot mode.
    ///     Pass false only to check the bare screenshot rig itself.
    ///   - gallery: the UI-test mock album, "populated" (default) or "empty".
    ///   - scene: the screenshot scene; nil launches screenshot mode with no
    ///     scene, so the depth view starts on the PERSISTED theme.
    static func app(scene: String?, uiTestMode: Bool = true, gallery: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-DeepsiScreenshotMode", "1",
            "-DeepsiScreenshotFixtures", fixturesPath,
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        if let scene {
            arguments += ["-DeepsiScreenshotScene", scene]
        }
        if uiTestMode {
            arguments += ["-DeepsiUITestMode", "1"]
        }
        if let gallery {
            arguments += ["-DeepsiUITestGallery", gallery]
        }
        app.launchArguments = arguments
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
        let shown = (object as? XCUIElement).map { ", it shows \(String(describing: $0.exists ? $0.value : nil))" } ?? ""
        XCTAssertEqual(result, .completed, "timed out waiting for \(predicate)\(shown)", file: file, line: line)
    }

    /// The UI-test mode's accessibility-only probe elements
    /// ("CapturedCount", "LastOpenedURL").
    func probe(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Waits until `element`'s accessibility value equals `value`.
    func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 10,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(NSPredicate(format: "value == %@", value), element, timeout: timeout, file: file, line: line)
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
        XCTAssertEqual(shutter.value as? String, "idle")
        let idleLabel = shutter.label
        XCTAssertFalse(idleLabel.isEmpty)

        // UI-test mode's silent recorder never asks for the microphone, so
        // no system alert can cover the shutter.
        shutter.press(forDuration: 0.8)
        waitForValue("recording", of: shutter)
        XCTAssertNotEqual(shutter.label, idleLabel, "long press switches the shutter to its stop icon")

        shutter.tap()
        waitForValue("idle", of: shutter)
        XCTAssertEqual(shutter.label, idleLabel)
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

/// The bare screenshot rig (Tools/capture_screenshots.sh launches it without
/// UI-test mode): its scenes must keep rendering the theme they promise.
final class ScreenshotRigUITests: XCTestCase {

    func testScreenshotSceneLiveAltStartsOnOrange() throws {
        try XCTSkipUnless(DeepsiUITestLaunch.fixturesAvailable,
                          "docs/screenshot-fixtures not reachable from the simulator")
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = DeepsiUITestLaunch.app(scene: "live-alt", uiTestMode: false)
        app.launch()
        defer { app.terminate() }
        let depth = app.images["DepthImage"]
        XCTAssertTrue(depth.waitForExistence(timeout: 15))
        XCTAssertEqual(depth.value as? String, "orange", "scene 02 renders the orange theme")
        XCTAssertFalse(app.descendants(matching: .any)["CapturedCount"].exists,
                       "UI-test instrumentation stays off in the bare rig")
        XCTAssertEqual(app.alerts.count, 0)
    }
}
