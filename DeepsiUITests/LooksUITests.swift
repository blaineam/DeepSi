//
//  LooksUITests.swift
//  DeepsiUITests
//
//  The looks picker, trying before buying, the mixer and the store. Hermetic:
//  the fake App Store lists every price and every purchase succeeds.
//

import XCTest

final class LooksUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
        app = nil
    }

    private var depth: XCUIElement { app.images["DepthImage"] }

    /// - Parameter owning: "Free" owns nothing, "Packs" owns everything, nil owns DeepSi Pro.
    private func launch(owning: String? = nil, scene: String = "live-blue") {
        app = DeepsiUITestLaunch.app(scene: scene)
        if let owning { app.launchArguments += ["-DeepsiUITest\(owning)", "1"] }
        app.launch()
        XCTAssertTrue(app.buttons["ShutterButton"].waitForExistence(timeout: 15))
    }

    private func openLooks() {
        app.buttons["LooksButton"].tap()
        XCTAssertTrue(app.navigationBars["Looks"].waitForExistence(timeout: 10))
    }

    private func scroll(to element: XCUIElement, in list: String, file: StaticString = #filePath, line: UInt = #line) {
        let list = app.scrollViews[list]
        for _ in 0..<12 where !(element.exists && element.isHittable) { list.swipeUp(velocity: .slow) }
        if !(element.exists && element.isHittable) {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        }
        XCTAssertTrue(element.exists && element.isHittable, "never reached \(element)", file: file, line: line)
    }

    func testPickingAThemeRecolorsTheLiveView() {
        launch()
        openLooks()
        app.buttons["Look.theme.purple"].tap()
        waitUntil("value == 'purple'", depth)
        app.buttons["LooksDoneButton"].tap()
        waitUntil("hittable == true", app.buttons["ShutterButton"])
        XCTAssertEqual(depth.value as? String, "purple", "the choice stays after closing")
    }

    func testAnUnlockedHeatLookIsKept() {
        launch(owning: "Packs")
        openLooks()
        let ironbow = app.buttons["Look.heat.ironbow"]
        scroll(to: ironbow, in: "LooksGrid")
        ironbow.tap()
        waitUntil("value == 'heat.ironbow'", depth)
        XCTAssertFalse(app.buttons["TryingBuyButton"].exists)
        app.buttons["LooksDoneButton"].tap()
        waitUntil("hittable == true", app.buttons["ShutterButton"])
        XCTAssertEqual(depth.value as? String, "heat.ironbow")
        depth.swipeLeft()
        waitUntil("value == 'heat.whiteHot'", depth)
    }

    /// Looks opens on the section of the look in use, with no scrolling.
    func testLooksOpensAtTheLookInUse() {
        launch(owning: "Packs")
        openLooks()
        let ironbow = app.buttons["Look.heat.ironbow"]
        scroll(to: ironbow, in: "LooksGrid")
        ironbow.tap()
        waitUntil("value == 'heat.ironbow'", depth)
        app.buttons["LooksDoneButton"].tap()
        waitUntil("hittable == true", app.buttons["ShutterButton"])
        openLooks()
        waitUntil("hittable == true", ironbow)
        XCTAssertFalse(app.buttons["Look.theme.red"].isHittable, "it no longer opens at the top")
    }

    func testALockedLookIsTriedLiveAndGoneAfterwards() {
        launch(owning: "Free")
        openLooks()
        let lava = app.buttons["Look.heat.lava"]
        scroll(to: lava, in: "LooksGrid")
        XCTAssertEqual(lava.value as? String, "Locked")
        lava.tap()
        waitUntil("value == 'heat.lava'", depth)
        XCTAssertTrue(app.buttons["TryingBuyButton"].waitForExistence(timeout: 5))
        app.buttons["LooksDoneButton"].tap()
        waitUntil("value == 'blue'", depth)
    }

    func testBuyingThePackKeepsTheTriedLook() {
        launch(owning: "Free")
        openLooks()
        let lava = app.buttons["Look.heat.lava"]
        scroll(to: lava, in: "LooksGrid")
        lava.tap()
        app.buttons["TryingBuyButton"].tap()
        let buy = app.buttons["StoreBuy.heat"]
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "the store opens on Heat Vision")
        waitUntil("enabled == true", buy)
        buy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["StoreUnlocked.heat"].waitForExistence(timeout: 10))
        app.buttons["ProDoneButton"].tap()
        app.buttons["LooksDoneButton"].tap()
        waitUntil("hittable == true", app.buttons["ShutterButton"])
        waitUntil("value == 'heat.lava'", depth)
    }

    func testHoldingTheShutterWithoutProOpensTheStoreOnPro() {
        launch(owning: "Free")
        app.buttons["ShutterButton"].press(forDuration: 0.8)
        XCTAssertTrue(app.staticTexts["ProTitle"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["StoreBuy.pro"].exists)
        XCTAssertTrue(app.buttons["ProDoneButton"].exists)
    }

    func testTheStoreListsProAndThreePacksWithPrices() {
        launch(owning: "Free")
        app.buttons["AboutButton"].tap()
        app.buttons["AboutPro"].tap()
        XCTAssertTrue(app.staticTexts["ProTitle"].waitForExistence(timeout: 10))
        for (item, price) in [("pro", "$3.99"), ("heat", "$1.99"), ("duo", "$1.99"), ("tint", "$1.99")] {
            let buy = app.buttons["StoreBuy.\(item)"]
            scroll(to: buy, in: "StoreList")
            XCTAssertTrue(buy.label.contains(price), "\(item) shows \(buy.label)")
        }
        scroll(to: app.buttons["ProRestoreButton"], in: "StoreList")
    }

    func testUltimateLifetimeIsSoldOnItsOwnScreenAndOpensEverything() {
        launch(owning: "Free")
        app.buttons["AboutButton"].tap()
        app.buttons["AboutPro"].tap()
        XCTAssertTrue(app.staticTexts["ProTitle"].waitForExistence(timeout: 10))
        let card = app.buttons["StoreUltimate"].firstMatch
        scroll(to: card, in: "StoreList")
        XCTAssertTrue(card.label.contains("$499.99"), "the card shows \(card.label)")
        card.tap()
        XCTAssertTrue(app.staticTexts["UltimateTitle"].waitForExistence(timeout: 10))
        let buy = app.buttons["UltimateBuyButton"]
        XCTAssertTrue(buy.isHittable, "the price is in view without scrolling")
        XCTAssertTrue(buy.label.contains("$499.99"), "the button shows \(buy.label)")
        let picture = XCTAttachment(screenshot: app.screenshot()); picture.name = "ultimate"; picture.lifetime = .keepAlways; add(picture)
        scroll(to: app.buttons["UltimateRestoreButton"], in: "UltimateList")
        buy.tap()
        XCTAssertTrue(app.descendants(matching: .any)["UltimateOwned"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(buy.exists)
    }

    func testMixingADualToneSavesAndShowsIt() {
        launch(owning: "Packs")
        openLooks()
        let mix = app.buttons["MixDuoButton"]
        scroll(to: mix, in: "LooksGrid")
        mix.tap()
        XCTAssertTrue(app.buttons["MixerSwap"].waitForExistence(timeout: 10))
        let picture = XCTAttachment(screenshot: app.screenshot()); picture.name = "mixer"; picture.lifetime = .keepAlways; add(picture)
        XCTAssertLessThan(app.descendants(matching: .any)["MixerNear"].firstMatch.frame.maxY, app.buttons["MixerSave"].frame.minY,
                          "both colors show above Save")
        app.buttons["MixerSwap"].tap()
        app.buttons["MixerSave"].tap()
        waitUntil("value BEGINSWITH 'myduo.'", depth)
    }
}
