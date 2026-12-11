import XCTest
import StoreKit
@testable import Deepsi

final class ProAccessTests: XCTestCase {
    private let order = DepthColorTheme.allCases

    func testFreeThemesAreBlueGreenRed() {
        XCTAssertEqual(Set(ProAccess.freeThemes), [.red, .green, .blue])
        XCTAssertTrue(ProAccess.isFree(.blue))
        XCTAssertFalse(ProAccess.isFree(.purple))
    }

    func testGrandfathering() {
        XCTAssertTrue(ProAccess.isGrandfathered(originalAppVersion: "1"))
        XCTAssertTrue(ProAccess.isGrandfathered(originalAppVersion: "10"))
        XCTAssertTrue(ProAccess.isGrandfathered(originalAppVersion: "19"))
        XCTAssertFalse(ProAccess.isGrandfathered(originalAppVersion: "20"))
        XCTAssertFalse(ProAccess.isGrandfathered(originalAppVersion: "21"))
        XCTAssertFalse(ProAccess.isGrandfathered(originalAppVersion: nil))
        XCTAssertFalse(ProAccess.isGrandfathered(originalAppVersion: "1.0"), "an unparsable version must never unlock")
        XCTAssertFalse(ProAccess.isGrandfathered(originalAppVersion: ""))
    }

    func testProCyclesEverythingAndWraps() {
        var seen: [DepthColorTheme] = []
        var theme = DepthColorTheme.red
        for _ in 0..<order.count {
            guard case .move(let next) = ProAccess.step(from: theme, forward: true, order: order, isPro: true) else { return XCTFail() }
            seen.append(next); theme = next
        }
        XCTAssertEqual(Set(seen), Set(order))
        XCTAssertEqual(theme, .red, "a full lap returns to the start")
        XCTAssertEqual(ProAccess.step(from: .red, forward: false, order: order, isPro: true), .move(to: .darkGray))
    }

    func testFreeUserMovesThroughFreeThemesThenHitsTheSheet() {
        // Free themes in app order: red, green, blue.
        XCTAssertEqual(ProAccess.step(from: .red, forward: true, order: order, isPro: false), .move(to: .green))
        XCTAssertEqual(ProAccess.step(from: .green, forward: true, order: order, isPro: false), .move(to: .blue))
        XCTAssertEqual(ProAccess.step(from: .blue, forward: true, order: order, isPro: false), .needsPro)
        XCTAssertEqual(ProAccess.step(from: .red, forward: false, order: order, isPro: false), .needsPro)
        XCTAssertEqual(ProAccess.step(from: .blue, forward: false, order: order, isPro: false), .move(to: .green))
    }

    func testALockedSavedThemeFallsBackToAFreeOne() {
        XCTAssertEqual(ProAccess.step(from: .purple, forward: true, order: order, isPro: false), .move(to: .red))
        XCTAssertEqual(ProAccess.effectiveTheme(saved: .purple, isPro: false), .red)
        XCTAssertEqual(ProAccess.effectiveTheme(saved: .purple, isPro: true), .purple)
        XCTAssertEqual(ProAccess.effectiveTheme(saved: .green, isPro: false), .green)
    }

    func testEveryThemeIsReachableWithPro() {
        for theme in order {
            XCTAssertEqual(ProAccess.step(from: theme, forward: true, order: order, isPro: true), .move(to: order[(order.firstIndex(of: theme)! + 1) % order.count]))
        }
    }

    // MARK: Store with a fake App Store

    private struct FakeSource: ProEntitlementSource {
        var original: String?
        var purchased = false
        func originalAppVersion() async -> String? { original }
        func hasVerifiedPurchase() async -> Bool { purchased }
        func product() async -> Product? { nil }
        func purchase() async throws -> Bool { true }
        func sync() async {}
    }

    @MainActor
    func testStoreUnlocksForGrandfatheredOrPurchasedOnly() async {
        let suite = UserDefaults(suiteName: "ProAccessTests.\(UUID().uuidString)")!
        let free = ProStore(source: FakeSource(original: "25"), defaults: suite)
        await free.refresh()
        XCTAssertFalse(free.isPro)

        let old = ProStore(source: FakeSource(original: "10"), defaults: suite)
        await old.refresh()
        XCTAssertTrue(old.isPro)

        let suite2 = UserDefaults(suiteName: "ProAccessTests.\(UUID().uuidString)")!
        let bought = ProStore(source: FakeSource(original: "25", purchased: true), defaults: suite2)
        await bought.refresh()
        XCTAssertTrue(bought.isPro)
        // The cached answer lets a later launch start unlocked while offline.
        XCTAssertTrue(ProStore(source: FakeSource(original: nil), defaults: suite2).isPro)
    }

    @MainActor
    func testRestoreWithNothingToRestoreSaysSo() async {
        let suite = UserDefaults(suiteName: "ProAccessTests.\(UUID().uuidString)")!
        let store = ProStore(source: FakeSource(original: "25"), defaults: suite)
        await store.restore()
        XCTAssertFalse(store.isPro)
        XCTAssertNotNil(store.message)
    }
}
