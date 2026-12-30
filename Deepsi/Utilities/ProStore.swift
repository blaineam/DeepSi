//
//  ProStore.swift
//  Deepsi
//
//  StoreKit and state for DeepSi Pro, the look packs and Ultimate Lifetime. Decisions live in
//  ProAccess and LookRules (pure); this file gathers the facts (purchases,
//  first-install build, Miller Suite) and publishes them.
//

import Combine
import Foundation
import StoreKit

/// Where entitlement facts come from, so tests can drive the store.
protocol ProEntitlementSource {
    /// The build someone first installed; nil when the App Store can't say (offline, not verified).
    func originalAppVersion() async -> String?
    func purchasedProductIDs() async -> Set<String>
    /// Display prices of what is on sale, by product id.
    func prices() async -> [String: String]
    func purchase(productID: String) async throws -> Bool
    func isSuiteMember() async -> Bool
    /// Ultimate Lifetime, bought here or in another of the owner's apps.
    func ownsLifetime() async -> Bool
    func sync() async
}

extension ProEntitlementSource {
    func isSuiteMember() async -> Bool { false }
    func ownsLifetime() async -> Bool { false }
}

struct StoreKitProSource: ProEntitlementSource {
    func originalAppVersion() async -> String? {
        guard case .verified(let tx)? = try? await AppTransaction.shared else { return nil }
        return tx.originalAppVersion
    }

    func purchasedProductIDs() async -> Set<String> {
        var ids: Set<String> = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil, Unlock.unlock(forProductID: tx.productID) != nil {
                ids.insert(tx.productID)
            }
        }
        return ids
    }

    func prices() async -> [String: String] {
        let products = (try? await Product.products(for: Unlock.allCases.map(\.productID) + [SuiteMembership.lifetimeProductID])) ?? []
        return Dictionary(products.map { ($0.id, $0.displayPrice) }, uniquingKeysWith: { first, _ in first })
    }

    func purchase(productID: String) async throws -> Bool {
        guard let product = try await Product.products(for: [productID]).first else { return false }
        switch try await product.purchase() {
        case .success(let result):
            guard case .verified(let tx) = result else { return false }
            await tx.finish()
            return true
        default:
            return false
        }
    }

    func isSuiteMember() async -> Bool { await SuiteMembership.isActive() }

    func ownsLifetime() async -> Bool {
        // The App Store's own record of this app is enough here, so a buyer never depends on the shared copy.
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil, tx.productID == SuiteMembership.lifetimeProductID {
                _ = await SuiteMembership.isActive() // passes it on to the other apps
                return true
            }
        }
        return await SuiteMembership.isLifetime()
    }

    func sync() async { try? await AppStore.sync() }
}

@MainActor
final class ProStore: ObservableObject {
    static let shared = ProStore()

    /// Everything unlocked right now, whatever the reason.
    @Published private(set) var owned: Set<Unlock> = []
    /// Installed before anything cost money, so DeepSi Pro is theirs.
    @Published private(set) var isEarlierInstall = false
    @Published private(set) var isSuiteMember = false
    /// Ultimate Lifetime is theirs: a suite member who has nothing left to buy.
    @Published private(set) var ownsLifetime = false
    @Published private(set) var prices: [Unlock: String] = [:]
    /// The purchase under way, if any.
    @Published private(set) var buying: Unlock?
    /// Ultimate Lifetime's price; nil while the App Store doesn't list it, and then it isn't offered.
    @Published private(set) var lifetimePrice: String?
    @Published private(set) var isBuyingLifetime = false
    @Published private(set) var isRestoring = false
    @Published var message: String?

    var isPro: Bool { owned.contains(.pro) }
    var isWorking: Bool { buying != nil || isBuyingLifetime || isRestoring }

    private let source: ProEntitlementSource
    private let defaults: UserDefaults
    private var purchased: Set<Unlock> = []
    private var updates: Task<Void, Never>?

    private enum Key {
        static let purchased = "DEEPSI.unlocks.purchased"
        static let earlier = "DEEPSI.unlocks.earlierInstall"
        static let suite = "DEEPSI.unlocks.suite"
        static let lifetime = "DEEPSI.unlocks.lifetime"
    }

    /// The last verified answers are cached so the app starts unlocked offline; they are re-checked on every launch.
    init(source: ProEntitlementSource = ProStore.defaultSource, defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        purchased = Set((defaults.stringArray(forKey: Key.purchased) ?? []).compactMap(Unlock.init(rawValue:)))
        isEarlierInstall = defaults.bool(forKey: Key.earlier)
        isSuiteMember = defaults.bool(forKey: Key.suite)
        ownsLifetime = defaults.bool(forKey: Key.lifetime)
        owned = ProAccess.owned(purchased: purchased, grandfathered: isEarlierInstall, suite: isSuiteMember)
        #if DEBUG
        if let hermetic = Self.hermeticUnlocks { owned = hermetic }
        #endif
    }

    nonisolated static var defaultSource: ProEntitlementSource {
        #if DEBUG
        if UITestMode.isActive || ScreenshotMode.isActive { return FakeProSource() }
        #endif
        return StoreKitProSource()
    }

    #if DEBUG
    /// The hermetic UI-test and screenshot modes have no App Store. They own DeepSi Pro unless a test passes
    /// -DeepsiUITestFree 1 (owns nothing) or -DeepsiUITestPacks 1 (owns everything).
    static var hermeticUnlocks: Set<Unlock>? {
        let args = ProcessInfo.processInfo.arguments
        guard UITestMode.isActive || ScreenshotMode.isActive else { return nil }
        if ScreenshotMode.scene?.sellsNothingYet == true || ScreenshotMode.value(for: "-DeepsiUITestFree", in: args) == "1" { return [] }
        if ScreenshotMode.scene?.showsPaidLooks == true || ScreenshotMode.value(for: "-DeepsiUITestPacks", in: args) == "1" { return Set(Unlock.allCases) }
        return [.pro]
    }

    /// Unit tests that exercise the locked looks flip the answer directly.
    func setProForTesting(_ value: Bool) { owned = value ? [.pro] : [] }
    func setOwnedForTesting(_ value: Set<Unlock>) { owned = value }
    #endif

    func has(_ unlock: Unlock) -> Bool { owned.contains(unlock) }

    func start() {
        guard updates == nil else { return }
        #if DEBUG
        if Self.hermeticUnlocks != nil { Task { await refresh() }; return }
        #endif
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let tx) = result { await tx.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        if prices.isEmpty || lifetimePrice == nil {
            let found = await source.prices()
            var listed: [Unlock: String] = [:]
            for (id, price) in found { if let unlock = Unlock.unlock(forProductID: id) { listed[unlock] = price } }
            if !listed.isEmpty { prices = listed }
            lifetimePrice = found[SuiteMembership.lifetimeProductID] ?? lifetimePrice
        }
        #if DEBUG
        // Hermetic modes keep what they started with, plus what the test buys.
        if Self.hermeticUnlocks != nil { announce(); return }
        #endif
        // No answer is not a "no": someone who had DeepSi before Pro keeps it while the App Store is unreachable.
        if let first = await source.originalAppVersion() {
            isEarlierInstall = ProAccess.isGrandfathered(originalAppVersion: first)
            defaults.set(isEarlierInstall, forKey: Key.earlier)
        }
        purchased = Set(await source.purchasedProductIDs().compactMap(Unlock.unlock(forProductID:)))
        let lifetime = await source.ownsLifetime()
        let member = await source.isSuiteMember()
        setSuite(member: member || lifetime, lifetime: lifetime)
        publish()
    }

    private func setSuite(member: Bool, lifetime: Bool) {
        isSuiteMember = member
        ownsLifetime = lifetime
        defaults.set(member, forKey: Key.suite)
        defaults.set(lifetime, forKey: Key.lifetime)
    }

    /// True when the purchase went through.
    @discardableResult
    func buy(_ unlock: Unlock) async -> Bool {
        guard !isWorking else { return false }
        buying = unlock
        message = nil
        defer { buying = nil }
        do {
            guard try await source.purchase(productID: unlock.productID) else { return false }
            purchased.insert(unlock)
            #if DEBUG
            if let hermetic = Self.hermeticUnlocks { owned = hermetic.union(owned).union([unlock]); announce(); return true }
            #endif
            publish()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    /// Ultimate Lifetime: everything in DeepSi, and the owner's other apps and games. True when the purchase went through.
    @discardableResult
    func buyLifetime() async -> Bool {
        guard !isWorking else { return false }
        isBuyingLifetime = true
        message = nil
        defer { isBuyingLifetime = false }
        do {
            guard try await source.purchase(productID: SuiteMembership.lifetimeProductID) else { return false }
            #if DEBUG
            if Self.hermeticUnlocks != nil {
                (isSuiteMember, ownsLifetime, owned) = (true, true, Set(Unlock.allCases))
                announce()
                return true
            }
            #endif
            await refresh()
            // Paid is paid, even if the record isn't readable yet; the next refresh has the final word.
            setSuite(member: true, lifetime: true)
            publish()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func restore() async {
        guard !isWorking else { return }
        isRestoring = true
        message = nil
        defer { isRestoring = false }
        await source.sync()
        await refresh()
        if owned.isEmpty { message = String(localized: "No earlier purchase was found for this Apple Account.") }
    }

    private func publish() {
        defaults.set(purchased.map(\.rawValue).sorted(), forKey: Key.purchased)
        owned = ProAccess.owned(purchased: purchased, grandfathered: isEarlierInstall, suite: isSuiteMember)
        announce()
    }

    /// The live view re-reads its look: something may have been unlocked, or refunded.
    private func announce() {
        NotificationCenter.default.post(name: DeepsiSettings.colorThemeChangedNotification, object: nil)
    }
}

#if DEBUG
/// UI-test and screenshot modes: everything is listed at its planned price and every purchase succeeds.
struct FakeProSource: ProEntitlementSource {
    func originalAppVersion() async -> String? { nil }
    func purchasedProductIDs() async -> Set<String> { [] }
    func prices() async -> [String: String] {
        var listed = Dictionary(uniqueKeysWithValues: Unlock.allCases.map { ($0.productID, $0 == .pro ? "$3.99" : "$1.99") })
        listed[SuiteMembership.lifetimeProductID] = "$499.99"
        return listed
    }
    func purchase(productID: String) async throws -> Bool { true }
    func sync() async {}
}
#endif
