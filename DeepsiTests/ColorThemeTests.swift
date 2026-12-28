//
//  ColorThemeTests.swift
//  DeepsiTests
//
//  The 12 depth color themes: swipe-direction mapping, next/previous
//  cycling with wraparound, persistence, restore at launch and the live
//  recolor when Shortcuts changes the theme.
//

import XCTest
@testable import Deepsi

final class ColorThemeTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "ColorThemeTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        DeepsiSettings.defaults = defaults
        MainActor.assumeIsolated { ProStore.shared.setProForTesting(true) }
    }

    override func tearDown() {
        MainActor.assumeIsolated { ProStore.shared.setProForTesting(false) }
        DeepsiSettings.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeController() -> StubCaptureDepthMapViewController {
        StubCaptureDepthMapViewController()
    }

    // MARK: - Theme list

    func testControllerColorsMatchThemeOrder() {
        XCTAssertEqual(makeController().colors, DepthColorTheme.allCases.map(\.uiColor),
                       "swipe order must be the theme order Shortcuts exposes")
    }

    func testDynamicFillColorMatchesFillTheme() {
        XCTAssertEqual(DepthColorTheme.matching(.systemFill), .fill)
        XCTAssertEqual(DepthColorTheme.matching(.darkGray), .darkGray)
        XCTAssertNil(DepthColorTheme.matching(UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1)))
    }

    // MARK: - Cycling

    func testNextColorFromLastWrapsToFirst() {
        let vc = makeController()
        vc.color = .darkGray
        vc.nextColor()
        XCTAssertEqual(vc.color, .red)
        XCTAssertEqual(DeepsiSettings.colorTheme, .red)
    }

    func testPreviousColorFromFirstWrapsToLast() {
        let vc = makeController()
        vc.color = .red
        vc.previousColor()
        XCTAssertEqual(vc.color, .darkGray)
        XCTAssertEqual(DeepsiSettings.colorTheme, .darkGray)
    }

    func testFullForwardCyclePersistsEveryTheme() {
        let vc = makeController()
        vc.color = .red
        let expected = Array(DepthColorTheme.allCases.dropFirst()) + [.red]
        var persisted: [DepthColorTheme] = []
        for _ in expected {
            vc.nextColor()
            persisted.append(DeepsiSettings.colorTheme)
        }
        XCTAssertEqual(persisted, expected, "each step (incl. the dynamic .fill) persists its theme")
    }

    func testFullBackwardCycleVisitsEveryThemeInReverse() {
        let vc = makeController()
        vc.color = .red
        var seen: [DepthColorTheme] = []
        for _ in 0..<DepthColorTheme.allCases.count {
            vc.previousColor()
            seen.append(DeepsiSettings.colorTheme)
        }
        XCTAssertEqual(seen, Array(DepthColorTheme.allCases.reversed()))
    }

    func testNextThenPreviousIsIdentity() {
        let vc = makeController()
        vc.color = .cyan
        vc.nextColor()
        XCTAssertEqual(vc.color, .blue)
        vc.previousColor()
        XCTAssertEqual(vc.color, .cyan)
    }

    // MARK: - Restore / live recolor

    func testNewControllerStartsFromPersistedTheme() {
        DeepsiSettings.colorTheme = .purple
        XCTAssertEqual(makeController().color, .purple)
    }

    func testDefaultThemeIsBlueWhenNothingPersisted() {
        XCTAssertEqual(makeController().color, .blue)
    }

    func testThemeChangedNotificationRecolorsLiveController() {
        let vc = makeController()
        vc.loadViewIfNeeded() // registers the observers
        DeepsiSettings.colorTheme = .brown
        NotificationCenter.default.post(name: DeepsiSettings.colorThemeChangedNotification, object: nil)
        XCTAssertEqual(vc.color, .brown)
    }

    func testSwipeNotificationsCycleTheLiveController() {
        let vc = makeController()
        vc.loadViewIfNeeded()
        vc.color = .green
        // Only observe our controller's reaction; the host app's controller
        // also cycles, which is harmless with the isolated defaults suite.
        NotificationCenter.default.post(name: ContentView.colorNotification(for: .right)!, object: nil)
        XCTAssertEqual(vc.color, .systemMint)
        NotificationCenter.default.post(name: ContentView.colorNotification(for: .left)!, object: nil)
        XCTAssertEqual(vc.color, .green)
    }

    // MARK: - Swipe classification (ContentView)

    /// A tap takes a photo, a hold records, and either one stops a running recording.
    func testShutterActionForTapAndHold() {
        XCTAssertEqual(ContentView.shutterAction(held: false, recording: false), .takePhoto)
        XCTAssertEqual(ContentView.shutterAction(held: true, recording: false), .startRecording)
        XCTAssertEqual(ContentView.shutterAction(held: false, recording: true), .stopRecording)
        XCTAssertEqual(ContentView.shutterAction(held: true, recording: true), .stopRecording)
    }

    /// A press is judged by its touch times: a quick tap stays a tap however late the app handles it.
    func testPressIsAHoldOnlyFromTheHoldTime() {
        XCTAssertFalse(ShutterPressRecognizer.isHold(downAt: 100, upAt: 100.05))
        XCTAssertFalse(ShutterPressRecognizer.isHold(downAt: 100, upAt: 100.25))
        XCTAssertTrue(ShutterPressRecognizer.isHold(downAt: 100, upAt: 100.35))
        XCTAssertTrue(ShutterPressRecognizer.isHold(downAt: 100, upAt: 102))
    }

    /// A wait that ends late lets a pending release arrive instead of starting a recording.
    func testLateWaitIsNotAHoldYet() {
        XCTAssertFalse(ShutterPressRecognizer.ranLate(dueAt: 100, now: 100.01))
        XCTAssertTrue(ShutterPressRecognizer.ranLate(dueAt: 100, now: 100.4))
    }

    func testHorizontalSwipesBeyondThreshold() {
        let start = CGPoint(x: 100, y: 100)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 125, y: 100)), .left)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 75, y: 100)), .right)
    }

    func testThresholdIsStrictlyGreaterThan24Points() {
        let start = CGPoint(x: 100, y: 100)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 124, y: 100)), .none)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 76, y: 100)), .none)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 100, y: 124)), .none)
    }

    func testVerticalSwipes() {
        let start = CGPoint(x: 100, y: 100)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 100, y: 200)), .down)
        XCTAssertEqual(ContentView.direction(from: start, to: CGPoint(x: 100, y: 0)), .up)
    }

    func testHorizontalWinsOverVertical() {
        XCTAssertEqual(ContentView.direction(from: .zero, to: CGPoint(x: 30, y: 300)), .left)
    }

    func testOnlyHorizontalSwipesChangeColor() {
        XCTAssertEqual(ContentView.colorNotification(for: .left), Notification.Name("DEEPSI.previousColor"))
        XCTAssertEqual(ContentView.colorNotification(for: .right), Notification.Name("DEEPSI.nextColor"))
        XCTAssertNil(ContentView.colorNotification(for: .up))
        XCTAssertNil(ContentView.colorNotification(for: .down))
        XCTAssertNil(ContentView.colorNotification(for: .none))
    }
}
