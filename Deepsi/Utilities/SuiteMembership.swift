//
//  SuiteMembership.swift
//  Deepsi
//
//  Someone who has the Miller Suite from another of the owner's apps has
//  everything in DeepSi too. DeepSi sells one thing of the Suite itself, the
//  one-time Ultimate Lifetime (UltimateView.swift), and shares it with the
//  other apps through the keychain group. The subscriptions are not sold here.
//
//  Compiles to "no" without the MillerSuite package.
//

import Foundation
#if canImport(MillerSuite)
import MillerSuite
#endif

enum SuiteMembership {
    static let bundleID = "com.blainemiller.Deepsi"
    /// `<team>.com.blainemiller.suite`: the keychain group every app of the Suite shares.
    static let keychainGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    /// Ultimate Lifetime as DeepSi sells it: one payment, every app and game.
    static let lifetimeProductID = "com.blainemiller.Deepsi.suite.ultimate.lifetime"

    #if canImport(MillerSuite)
    private static let access: SuiteAccess? = {
        guard let root = Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer").flatMap({ try? Data(contentsOf: $0) }),
              let list = Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json").flatMap({ try? Data(contentsOf: $0) }),
              let catalog = try? SuiteCatalog(registryJSON: list) else { return nil }
        let verifier = SuiteVerifier(trust: AppleChainTrust(rootCertificateDER: root),
                                     allowedBundleIDs: catalog.sellingBundleIDs,
                                     // TestFlight and App Review buy in Apple's sandbox; an App Store install still takes real purchases only.
                                     acceptedEnvironments: SuiteEnvironment.forThisBuild)
        return SuiteAccess(verifier: verifier,
                           stores: [KeychainEntitlementStore(accessGroup: keychainGroup, service: keychainService)],
                           own: StoreKitSuiteSource(bundleID: bundleID),
                           catalog: catalog)
    }()

    static func isActive() async -> Bool {
        guard let access else { return false }
        await access.refresh()
        return await access.covers(bundleID: bundleID)
    }

    /// Ultimate Lifetime, bought here or in another of the apps.
    static func isLifetime() async -> Bool {
        guard let access else { return false }
        return await access.refresh()?.isLifetime ?? false
    }
    #else
    static func isActive() async -> Bool { false }
    static func isLifetime() async -> Bool { false }
    #endif
}
