//
//  SuiteMembership.swift
//  Deepsi
//
//  Someone who subscribes to the Miller Suite in another of the owner's apps
//  has everything in DeepSi too. The subscription itself is not sold here.
//
//  Compiles to "no" until the MillerSuite package is linked to the target and
//  the shared keychain group is in the entitlements (docs/looks-and-packs.md).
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

    #if canImport(MillerSuite)
    private static let access: SuiteAccess? = {
        guard let root = Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer").flatMap({ try? Data(contentsOf: $0) }),
              let list = Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json").flatMap({ try? Data(contentsOf: $0) }),
              let catalog = try? SuiteCatalog(registryJSON: list) else { return nil }
        #if DEBUG
        let environments: Set<SuiteEnvironment> = [.production, .sandbox, .xcode]
        #else
        let environments: Set<SuiteEnvironment> = [.production]
        #endif
        let verifier = SuiteVerifier(trust: AppleChainTrust(rootCertificateDER: root),
                                     allowedBundleIDs: catalog.sellingBundleIDs,
                                     acceptedEnvironments: environments)
        return SuiteAccess(verifier: verifier,
                           stores: [KeychainEntitlementStore(accessGroup: keychainGroup, service: keychainService)],
                           catalog: catalog)
    }()

    static func isActive() async -> Bool {
        guard let access else { return false }
        await access.refresh()
        return await access.covers(bundleID: bundleID)
    }
    #else
    static func isActive() async -> Bool { false }
    #endif
}
