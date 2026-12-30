import XCTest
import StoreKit
@testable import Deepsi

final class ProAccessTests: XCTestCase {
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

    // MARK: Store with a fake App Store

    private struct FakeSource: ProEntitlementSource {
        var original: String?
        var purchased: Set<String> = []
        var suite = false
        var lifetime = false
        var sells = true
        var listed = [Unlock.pro.productID: "$3.99", "something.else": "$9.99"]
        func originalAppVersion() async -> String? { original }
        func purchasedProductIDs() async -> Set<String> { purchased }
        func prices() async -> [String: String] { listed }
        func purchase(productID: String) async throws -> Bool { sells }
        func isSuiteMember() async -> Bool { suite }
        func ownsLifetime() async -> Bool { lifetime }
        func sync() async {}
    }

    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "ProAccessTests.\(UUID().uuidString)")! }

    @MainActor
    func testANewPersonOwnsNothingAndAnEarlierOneOwnsPro() async {
        let new = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        await new.refresh()
        XCTAssertEqual(new.owned, [])
        XCTAssertFalse(new.isPro)

        let earlier = ProStore(source: FakeSource(original: "10"), defaults: freshDefaults())
        await earlier.refresh()
        XCTAssertEqual(earlier.owned, [.pro], "Pro, not the new packs")
        XCTAssertTrue(earlier.isEarlierInstall)
    }

    @MainActor
    func testPurchasesUnlockOnlyWhatWasBoughtAndSurviveOffline() async {
        let defaults = freshDefaults()
        let store = ProStore(source: FakeSource(original: "25", purchased: [Unlock.heat.productID]), defaults: defaults)
        await store.refresh()
        XCTAssertEqual(store.owned, [.heat])
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(ProStore(source: FakeSource(original: nil), defaults: defaults).owned, [.heat], "starts unlocked offline")
    }

    /// The App Store not answering is not a no.
    @MainActor
    func testAnEarlierInstallKeepsProWhenTheAppStoreCannotSay() async {
        let defaults = freshDefaults()
        await ProStore(source: FakeSource(original: "10"), defaults: defaults).refresh()
        let offline = ProStore(source: FakeSource(original: nil), defaults: defaults)
        await offline.refresh()
        XCTAssertTrue(offline.isPro)
    }

    @MainActor
    func testARefundTakesThePackAway() async {
        let defaults = freshDefaults()
        await ProStore(source: FakeSource(original: "25", purchased: [Unlock.duo.productID]), defaults: defaults).refresh()
        let after = ProStore(source: FakeSource(original: "25"), defaults: defaults)
        await after.refresh()
        XCTAssertEqual(after.owned, [])
    }

    @MainActor
    func testSuiteMembersHaveEverything() async {
        let store = ProStore(source: FakeSource(original: "25", suite: true), defaults: freshDefaults())
        await store.refresh()
        XCTAssertEqual(store.owned, Set(Unlock.allCases))
        XCTAssertTrue(store.isSuiteMember)
    }

    // MARK: Ultimate Lifetime

    func testTheLifetimeProductIsTheSuitesOwnForDeepSi() {
        XCTAssertEqual(SuiteMembership.lifetimeProductID, SuiteMembership.bundleID + ".suite.ultimate.lifetime")
        XCTAssertNil(Unlock.unlock(forProductID: SuiteMembership.lifetimeProductID), "it is not one of the looks")
    }

    @MainActor
    func testLifetimeOwnersHaveEverythingAlsoOffline() async {
        let defaults = freshDefaults()
        let store = ProStore(source: FakeSource(original: "25", lifetime: true), defaults: defaults)
        await store.refresh()
        XCTAssertEqual(store.owned, Set(Unlock.allCases))
        XCTAssertTrue(store.ownsLifetime)
        XCTAssertTrue(store.isSuiteMember, "owning it is being a member, whatever the shared copy says")
        let offline = ProStore(source: FakeSource(original: nil), defaults: defaults)
        XCTAssertTrue(offline.ownsLifetime)
        XCTAssertEqual(offline.owned, Set(Unlock.allCases))
    }

    @MainActor
    func testASubscriberDoesNotOwnLifetime() async {
        let store = ProStore(source: FakeSource(original: "25", suite: true), defaults: freshDefaults())
        await store.refresh()
        XCTAssertTrue(store.isSuiteMember)
        XCTAssertFalse(store.ownsLifetime)
    }

    @MainActor
    func testARefundedLifetimeTakesEverythingAway() async {
        let defaults = freshDefaults()
        await ProStore(source: FakeSource(original: "25", lifetime: true), defaults: defaults).refresh()
        let after = ProStore(source: FakeSource(original: "25"), defaults: defaults)
        await after.refresh()
        XCTAssertFalse(after.ownsLifetime)
        XCTAssertEqual(after.owned, [])
    }

    @MainActor
    func testLifetimeIsOfferedOnlyWhenTheAppStoreListsIt() async {
        let missing = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        await missing.refresh()
        XCTAssertNil(missing.lifetimePrice)

        let listed = ProStore(source: FakeSource(original: "25", listed: [SuiteMembership.lifetimeProductID: "$499.99"]), defaults: freshDefaults())
        await listed.refresh()
        XCTAssertEqual(listed.lifetimePrice, "$499.99")
        XCTAssertEqual(listed.prices, [:], "never shown as a look's price")
    }

    /// Buying opens everything at once, even before the purchase record can be read back.
    @MainActor
    func testBuyingLifetimeOpensEverythingAndCancellingDoesNot() async {
        let store = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        let bought = await store.buyLifetime()
        XCTAssertTrue(bought)
        XCTAssertTrue(store.ownsLifetime)
        XCTAssertEqual(store.owned, Set(Unlock.allCases))
        XCTAssertFalse(store.isWorking)

        let cancelled = ProStore(source: FakeSource(original: "25", sells: false), defaults: freshDefaults())
        let went = await cancelled.buyLifetime()
        XCTAssertFalse(went)
        XCTAssertFalse(cancelled.ownsLifetime)
        XCTAssertEqual(cancelled.owned, [])
        XCTAssertNil(cancelled.message)
    }

    @MainActor
    func testBuyingUnlocksAtOnceAndACancelledPurchaseDoesNot() async {
        let store = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        await store.refresh()
        let bought = await store.buy(.tint)
        XCTAssertTrue(bought)
        XCTAssertEqual(store.owned, [.tint])
        XCTAssertFalse(store.isWorking)

        let cancelled = ProStore(source: FakeSource(original: "25", sells: false), defaults: freshDefaults())
        let went = await cancelled.buy(.tint)
        XCTAssertFalse(went)
        XCTAssertEqual(cancelled.owned, [])
        XCTAssertNil(cancelled.message, "cancelling is not an error")
    }

    @MainActor
    func testPricesAreReadForWhatDeepSiSells() async {
        let store = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        await store.refresh()
        XCTAssertEqual(store.prices, [.pro: "$3.99"])
    }

    @MainActor
    func testRestoreWithNothingToRestoreSaysSo() async {
        let store = ProStore(source: FakeSource(original: "25"), defaults: freshDefaults())
        await store.restore()
        XCTAssertFalse(store.isPro)
        XCTAssertNotNil(store.message)
    }
}
