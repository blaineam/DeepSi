//
//  ProAccess.swift
//  Deepsi
//
//  DeepSi Pro: a one-time purchase (non-consumable) that unlocks the full set
//  of color themes and depth video. The live depth view, depth photos, the
//  gallery and the Blue, Green and Red themes stay free.
//
//  People who installed before Pro existed keep everything (grandfathered by
//  the build they first installed, from StoreKit's AppTransaction).
//

import Foundation
import StoreKit

// MARK: - Pure decisions (unit-tested)

enum ProAccess {
    /// App Store product id of the one-time unlock.
    static let productID = "com.blainemiller.Deepsi.pro"

    /// The first build that sells Pro. Anyone whose original install was an
    /// earlier build had every feature for free and keeps it.
    static let firstPaidBuild = 20

    /// Posted when something locked is tapped; ContentView presents the sheet.
    static let showSheetNotification = Notification.Name("DEEPSI.showProSheet")

    /// Themes everyone gets.
    static let freeThemes: [DepthColorTheme] = [.red, .green, .blue]

    static func isFree(_ theme: DepthColorTheme) -> Bool { freeThemes.contains(theme) }

    /// `AppTransaction.originalAppVersion` is the CFBundleVersion of the first
    /// install on iOS. Unknown or unparsable means not grandfathered.
    static func isGrandfathered(originalAppVersion: String?) -> Bool {
        guard let raw = originalAppVersion, let build = Int(raw.trimmingCharacters(in: .whitespaces)) else { return false }
        return build < firstPaidBuild
    }

    /// What a swipe does next.
    enum ThemeStep: Equatable {
        case move(to: DepthColorTheme)
        /// The next step would leave the free themes: show the Pro sheet instead.
        case needsPro
    }

    /// One swipe through `order` (the app's full color order).
    /// Pro cycles every theme and wraps. Without Pro it moves only through the
    /// free themes (in the same relative order) and answers `needsPro` at the
    /// end of that list instead of wrapping, so the sheet is the way to more colors.
    static func step(from current: DepthColorTheme, forward: Bool, order: [DepthColorTheme], isPro: Bool) -> ThemeStep {
        let list = isPro ? order : order.filter(isFree)
        guard !list.isEmpty else { return .move(to: current) }
        guard let index = list.firstIndex(of: current) else {
            // The saved theme is locked (Pro lapsed or refunded): land on the first free one.
            return .move(to: list[0])
        }
        let next = forward ? index + 1 : index - 1
        if isPro { return .move(to: list[(next + list.count) % list.count]) }
        guard next >= 0, next < list.count else { return .needsPro }
        return .move(to: list[next])
    }

    /// The theme to actually use for a saved choice.
    static func effectiveTheme(saved: DepthColorTheme, isPro: Bool) -> DepthColorTheme {
        isPro || isFree(saved) ? saved : (freeThemes.first ?? .blue)
    }
}

// MARK: - Store

/// Where entitlement facts come from, so tests can drive the store.
protocol ProEntitlementSource {
    func originalAppVersion() async -> String?
    func hasVerifiedPurchase() async -> Bool
    func product() async -> Product?
    func purchase() async throws -> Bool
    func sync() async
}

struct StoreKitProSource: ProEntitlementSource {
    func originalAppVersion() async -> String? {
        guard case .verified(let tx)? = try? await AppTransaction.shared else { return nil }
        return tx.originalAppVersion
    }

    func hasVerifiedPurchase() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.productID == ProAccess.productID, tx.revocationDate == nil { return true }
        }
        return false
    }

    func product() async -> Product? {
        try? await Product.products(for: [ProAccess.productID]).first
    }

    func purchase() async throws -> Bool {
        guard let product = await product() else { return false }
        switch try await product.purchase() {
        case .success(let result):
            if case .verified(let tx) = result {
                await tx.finish()
                return true
            }
            return false
        default:
            return false
        }
    }

    func sync() async { try? await AppStore.sync() }
}

@MainActor
final class ProStore: ObservableObject {
    static let shared = ProStore()

    @Published private(set) var isPro: Bool
    @Published private(set) var product: Product?
    @Published private(set) var isWorking = false
    @Published var message: String?

    private let source: ProEntitlementSource
    private let defaults: UserDefaults
    private static let cacheKey = "DEEPSI.pro.cached"
    private var updates: Task<Void, Never>?

    /// The last verified answer is cached so the app starts unlocked offline; it
    /// is re-checked on every launch.
    init(source: ProEntitlementSource = StoreKitProSource(), defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        self.isPro = defaults.bool(forKey: Self.cacheKey)
        #if DEBUG
        if Self.hermeticPro { self.isPro = true }
        #endif
    }

    #if DEBUG
    /// The hermetic UI-test and screenshot modes have no App Store, so they run
    /// unlocked unless a test passes -DeepsiUITestFree 1 to see the free app.
    static var hermeticPro: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard UITestMode.isActive || ScreenshotMode.isActive else { return false }
        return ScreenshotMode.value(for: "-DeepsiUITestFree", in: args) != "1"
    }
    #endif

    #if DEBUG
    /// Unit tests that exercise the locked themes flip the answer directly.
    func setProForTesting(_ value: Bool) { isPro = value }
    #endif

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let tx) = result { await tx.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        #if DEBUG
        if Self.hermeticPro { set(true); return }
        #endif
        let grandfathered = ProAccess.isGrandfathered(originalAppVersion: await source.originalAppVersion())
        let purchased = await source.hasVerifiedPurchase()
        set(grandfathered || purchased)
        if product == nil { product = await source.product() }
    }

    func buy() async {
        isWorking = true
        defer { isWorking = false }
        do {
            if try await source.purchase() { set(true) }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        await source.sync()
        await refresh()
        if !isPro { message = String(localized: "No earlier purchase was found for this Apple Account.") }
    }

    private func set(_ value: Bool) {
        isPro = value
        defaults.set(value, forKey: Self.cacheKey)
        NotificationCenter.default.post(name: DeepsiSettings.colorThemeChangedNotification, object: nil)
    }
}
