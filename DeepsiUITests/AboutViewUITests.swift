//
//  AboutViewUITests.swift
//  DeepsiUITests
//
//  The About DeepSi sheet: MillerKit's support, rating and about sections.
//  In UI-test mode the rows' openURL hand-offs are captured on the
//  "LastOpenedURL" probe instead of leaving the app for Mail, the App Store
//  or Safari, so each row's destination is asserted without side effects.
//  MillerKit's rows carry no identifiers (it is a separate package), so they
//  are found by their English titles (the launch pins -AppleLanguages (en)).
//

import XCTest

final class AboutViewUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = DeepsiUITestLaunch.app(scene: "live-blue")
        app.launch()
        let about = app.buttons["AboutButton"]
        XCTAssertTrue(about.waitForExistence(timeout: 15), "main screen must load")
        about.tap()
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "About sheet title")
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    private var bar: XCUIElement { app.navigationBars["About DeepSi"] }
    private var form: XCUIElement { app.descendants(matching: .any)["AboutForm"] }
    private var lastURL: XCUIElement { probe("LastOpenedURL", in: app) }

    /// A row button whose label contains `title` (rows with a subtitle
    /// combine both into one label).
    private func row(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    /// Scrolls the form until `element` is hittable.
    private func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) never became reachable", file: file, line: line)
    }

    private func tapRow(_ title: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        let before = lastURL.value as? String ?? ""
        let button = row(title)
        reveal(button, file: file, line: line)
        button.tap()
        // Every row opens a different URL, so wait for the probe to change.
        waitUntil(NSPredicate(format: "value CONTAINS ':' AND value != %@", before), lastURL, file: file, line: line)
        return lastURL.value as? String ?? ""
    }

    func testAboutShowsAllSectionsAndRows() {
        for header in ["Feedback & Support", "Enjoying DeepSi?", "About"] {
            let text = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", header)).firstMatch
            reveal(text)
        }
        for title in ["Report an Issue", "Suggest a Feature", "Ask a Question",
                      "Rate DeepSi", "My Other Apps", "Privacy Policy", "App Website"] {
            reveal(row(title))
        }
        let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch
        reveal(version)
        XCTAssertNotNil(version.label.range(of: #"\d+\.\d+"#, options: .regularExpression),
                        "version row carries a version number: \(version.label)")
    }

    func testFeedbackRowsOpenMailtoDrafts() {
        XCTAssertEqual(lastURL.value as? String ?? "", "", "nothing opened yet")
        for (title, kind) in [("Report an Issue", "Bug Report"),
                              ("Suggest a Feature", "Feature Request"),
                              ("Ask a Question", "Question")] {
            let url = tapRow(title)
            XCTAssertTrue(url.hasPrefix("mailto:"), "\(title): \(url)")
            let decoded = url.removingPercentEncoding ?? url
            XCTAssertTrue(decoded.contains("subject=DeepSi — \(kind)"), "\(title) subject: \(decoded)")
        }
        XCTAssertTrue(bar.exists, "the app never left for Mail")
    }

    func testLinkRowsOpenTheirWebDestinations() {
        let rate = tapRow("Rate DeepSi")
        XCTAssertTrue(rate.hasPrefix("https://apps.apple.com/app/id"), rate)
        XCTAssertTrue(rate.hasSuffix("action=write-review"), rate)

        let privacy = tapRow("Privacy Policy")
        XCTAssertTrue(privacy.hasPrefix("https://"), privacy)
        XCTAssertTrue(privacy.contains("privacy"), privacy)

        let others = tapRow("My Other Apps")
        XCTAssertTrue(others.hasPrefix("https://"), others)
        XCTAssertNotEqual(others, privacy)
        XCTAssertTrue(bar.exists, "the app never left for the App Store or Safari")
    }

    func testDoneDismissesAndCaptureIsInteractive() {
        let done = app.buttons["AboutDoneButton"]
        XCTAssertTrue(done.isHittable, "Done stays reachable on every sheet style (iPad form sheet included)")
        done.tap()
        waitUntil("exists == false", bar)
        let shutter = app.buttons["ShutterButton"]
        waitUntil("hittable == true", shutter)
        shutter.tap()
        waitForValue("1", of: probe("CapturedCount", in: app))
    }
}
