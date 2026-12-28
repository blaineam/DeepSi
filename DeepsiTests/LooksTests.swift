//
//  LooksTests.swift
//  DeepsiTests
//
//  Heat Vision, Dual Tone and custom colors: the ramps, what is unlocked, and
//  where a swipe goes. No device, StoreKit or Photos.
//

import XCTest
@testable import Deepsi

final class ColorRampTests: XCTestCase {

    private func close(_ a: RGB, _ b: RGB, _ tolerance: Double = 0.01, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.red, b.red, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(a.green, b.green, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(a.blue, b.blue, accuracy: tolerance, file: file, line: line)
    }

    func testOklabRoundTrip() {
        for hex: UInt32 in [0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0x8F5BFF, 0xFF6B4A] {
            close(Oklab(RGB(hex: hex)).rgb, RGB(hex: hex), 0.004)
        }
    }

    func testRampEndsAreItsEndColorsAndNothingOverflows() {
        for look in DepthLook.builtIn {
            guard let ramp = look.fixedRamp, let far = ramp.stops.first, let near = ramp.stops.last else { continue }
            close(ramp.color(at: 0), far.color)
            close(ramp.color(at: 1), near.color)
            close(ramp.color(at: -4), far.color)
            close(ramp.color(at: 40), near.color)
            close(ramp.color(at: .nan), far.color)
            XCTAssertEqual(ramp.table().count, 256 * 4)
        }
    }

    /// Depth must stay readable: nearer is always lighter, or always darker, never both. The rainbow is the exception.
    func testLightnessRunsOneWay() {
        let looks = HeatLook.allCases.filter { $0 != .spectrum }.map(DepthLook.heat) + DuoPreset.allCases.map(DepthLook.duo)
        for look in looks {
            let light = stride(from: 0.0, through: 1.0, by: 0.02).map { look.fixedRamp!.color(at: $0).lightness }
            let rises = zip(light, light.dropFirst()).allSatisfy { $1 >= $0 - 0.012 }
            let falls = zip(light, light.dropFirst()).allSatisfy { $1 <= $0 + 0.012 }
            XCTAssertTrue(rises || falls, "\(look.id) doubles back")
            XCTAssertGreaterThan(abs(light.last! - light.first!), 0.2, "\(look.id) is too flat to show depth")
        }
    }

    /// The middle of a dual tone stays a color. Plain mixing would send these through gray-brown.
    func testDualTonesKeepTheirColorInTheMiddle() {
        for duo in DuoPreset.allCases {
            let ends = min(Oklab(duo.far).chroma, Oklab(duo.near).chroma)
            for t in [0.3, 0.5, 0.7] {
                let middle = Oklab(ColorRamp.blend(duo.far, duo.near, t, .vivid)).chroma
                XCTAssertGreaterThan(middle, ends * 0.7, "\(duo.rawValue) turns muddy at \(t)")
            }
        }
    }

    /// A theme still mixes exactly as it always has.
    func testThemesMixPlainly() {
        let ramp = ColorRamp.tint(RGB(1, 0.5, 0), background: .black)
        close(ramp.color(at: 0.5), RGB(0.5, 0.25, 0))
    }

    func testPaintFollowsTheTable() {
        let ramp = HeatLook.ironbow.ramp
        let table = ramp.table(), painted = ramp.paint([0, 128, 255])
        XCTAssertEqual(Array(painted[0..<4]), Array(table[0..<4]))
        XCTAssertEqual(Array(painted[4..<8]), Array(table[(128 * 4)..<(129 * 4)]))
        XCTAssertEqual(Array(painted[8..<12]), Array(table[(255 * 4)..<(256 * 4)]))
    }

    func testRGBCleansWhatItIsGiven() {
        XCTAssertEqual(RGB(-1, 2, .nan), RGB(0, 1, 0))
        XCTAssertEqual(RGB(hex: 0xFF8000).hexString, "#FF8000")
    }
}

final class LookRulesTests: XCTestCase {
    private let mine = CustomLooks(tints: [CustomTint(color: RGB(hex: 0x8F5BFF))],
                                   duos: [CustomDuo(far: RGB(hex: 0x1C2BD9), near: RGB(hex: 0xFF5FB0))])

    func testWhatEachLookNeeds() {
        XCTAssertNil(DepthLook.theme(.blue).unlock)
        XCTAssertEqual(DepthLook.theme(.purple).unlock, .pro)
        XCTAssertEqual(DepthLook.heat(.ironbow).unlock, .heat)
        XCTAssertEqual(DepthLook.duo(.miami).unlock, .duo)
        XCTAssertEqual(DepthLook.myDuo(mine.duos[0]).unlock, .duo)
        XCTAssertEqual(DepthLook.myTint(mine.tints[0]).unlock, .tint)
    }

    func testLookIDsAreUniqueAndProductIDsMapBack() {
        let ids = LookRules.order(custom: mine).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for unlock in Unlock.allCases { XCTAssertEqual(Unlock.unlock(forProductID: unlock.productID), unlock) }
        XCTAssertNil(Unlock.unlock(forProductID: "com.blainemiller.Deepsi.pack.other"))
    }

    /// The four ids are in App Store Connect; renaming a case would orphan purchases.
    func testProductIDsNeverChange() {
        XCTAssertEqual(Unlock.allCases.map(\.productID), [
            "com.blainemiller.Deepsi.pro", "com.blainemiller.Deepsi.pack.heat",
            "com.blainemiller.Deepsi.pack.duo", "com.blainemiller.Deepsi.pack.tint",
        ])
    }

    private func walk(from start: DepthLook, owned: Set<Unlock>, forward: Bool = true, steps: Int) -> [LookRules.Step] {
        var now = start, seen: [LookRules.Step] = []
        for _ in 0..<steps {
            let step = LookRules.step(from: now, forward: forward, custom: mine, owned: owned)
            seen.append(step)
            guard case .move(let next) = step else { break }
            now = next
        }
        return seen
    }

    func testWithNothingBoughtASwipePassesTheFreeThemesThenOffers() {
        XCTAssertEqual(walk(from: .theme(.red), owned: [], steps: 5), [.move(to: .theme(.green)), .move(to: .theme(.blue)), .offer])
        XCTAssertEqual(walk(from: .theme(.red), owned: [], forward: false, steps: 5), [.offer])
    }

    func testProAloneIsTheTwelveThemesAndWraps() {
        let expected = Array(DepthColorTheme.allCases.dropFirst()) + [.red]
        XCTAssertEqual(walk(from: .theme(.red), owned: [.pro], steps: 12), expected.map { .move(to: .theme($0)) })
        XCTAssertEqual(walk(from: .theme(.red), owned: [.pro], forward: false, steps: 1), [.move(to: .theme(.darkGray))])
    }

    /// Someone who bought one pack without Pro is never sent to the store by a swipe.
    func testAPackAloneWrapsThroughFreeThemesAndThatPack() {
        let steps = walk(from: .theme(.blue), owned: [.heat], steps: 9)
        XCTAssertEqual(steps.first, .move(to: .heat(.ironbow)))
        XCTAssertEqual(steps.last, .move(to: .theme(.red)))
        XCTAssertFalse(steps.contains(.offer))
    }

    func testEverythingIsReachableAndIncludesTheirOwn() {
        let all = LookRules.order(custom: mine)
        let steps = walk(from: all[0], owned: Set(Unlock.allCases), steps: all.count)
        XCTAssertEqual(steps, (all.dropFirst() + [all[0]]).map { .move(to: $0) })
        XCTAssertTrue(all.contains(.myTint(mine.tints[0])) && all.contains(.myDuo(mine.duos[0])))
    }

    func testALockedCurrentLookLandsOnSomethingTheyHave() {
        XCTAssertEqual(LookRules.step(from: .heat(.lava), forward: true, custom: mine, owned: []), .move(to: .theme(.red)))
    }

    func testResolvingASavedLook() {
        func resolve(_ id: String?, _ theme: DepthColorTheme = .blue, _ owned: Set<Unlock>) -> DepthLook {
            LookRules.resolve(savedID: id, savedTheme: theme, custom: mine, owned: owned)
        }
        XCTAssertEqual(resolve("heat.lava", .blue, [.heat]), .heat(.lava))
        XCTAssertEqual(resolve("heat.lava", .green, []), .theme(.green), "refunded: back to their theme")
        XCTAssertEqual(resolve("heat.lava", .purple, []), .theme(.red), "and to a free one if that is locked too")
        XCTAssertEqual(resolve("heat.gone", .blue, Set(Unlock.allCases)), .theme(.blue))
        XCTAssertEqual(resolve(nil, .purple, [.pro]), .theme(.purple))
        XCTAssertEqual(resolve(DepthLook.myDuo(mine.duos[0]).id, .blue, [.duo]), .myDuo(mine.duos[0]))
    }

    func testSavingReplacingRemovingAndTheLimit() {
        var looks = CustomLooks()
        var tint = CustomTint(color: RGB(hex: 0x123456))
        XCTAssertTrue(looks.save(.myTint(tint)))
        tint.color = RGB(hex: 0xABCDEF)
        XCTAssertTrue(looks.save(.myTint(tint)))
        XCTAssertEqual(looks.tints, [tint], "the same id is replaced, not added")
        XCTAssertFalse(looks.save(.theme(.red)))
        for _ in 1..<CustomLooks.limit { XCTAssertTrue(looks.save(.myTint(CustomTint(color: .white)))) }
        XCTAssertFalse(looks.save(.myTint(CustomTint(color: .white))), "full")
        XCTAssertTrue(looks.save(.myDuo(CustomDuo(far: .black, near: .white))), "duos have their own limit")
        looks.remove(.myTint(tint))
        XCTAssertEqual(looks.tints.count, CustomLooks.limit - 1)
    }

    func testCustomLooksSurviveSaving() throws {
        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(CustomLooks.self, from: data), mine)
    }

    func testADualToneOfTwoLikeColorsIsFlagged() {
        XCTAssertTrue(CustomDuo(far: RGB(hex: 0x204080), near: RGB(hex: 0x24458A)).isHardToRead)
        for duo in DuoPreset.allCases { XCTAssertFalse(CustomDuo(far: duo.far, near: duo.near).isHardToRead, duo.rawValue) }
    }

    /// Earlier installs keep what DeepSi had then. The packs are new for everyone; the Suite has it all.
    func testWhoOwnsWhat() {
        XCTAssertEqual(ProAccess.owned(purchased: [], grandfathered: true, suite: false), [.pro])
        XCTAssertEqual(ProAccess.owned(purchased: [.heat], grandfathered: true, suite: false), [.pro, .heat])
        XCTAssertEqual(ProAccess.owned(purchased: [.duo], grandfathered: false, suite: false), [.duo])
        XCTAssertEqual(ProAccess.owned(purchased: [], grandfathered: false, suite: true), Set(Unlock.allCases))
        XCTAssertEqual(ProAccess.owned(purchased: [], grandfathered: false, suite: false), [])
    }
}

/// What the live view shows: the saved look, one being tried, and someone's own colors.
@MainActor
final class LookSessionTests: XCTestCase {

    private var theme = DepthColorTheme.blue
    private var lookID: String?
    private var custom = CustomLooks()
    private var owned: Set<Unlock> = []

    override func setUp() async throws {
        theme = DeepsiSettings.colorTheme
        lookID = DeepsiSettings.lookID
        custom = DeepsiSettings.customLooks
        owned = ProStore.shared.owned
        DeepsiSettings.customLooks = CustomLooks()
    }

    override func tearDown() async throws {
        DeepsiSettings.customLooks = custom
        DeepsiSettings.save(LookRules.resolve(savedID: lookID, savedTheme: theme, custom: custom, owned: Set(Unlock.allCases)))
        ProStore.shared.setOwnedForTesting(owned)
    }

    func testALockedLookIsOnlyTriedAndAnOwnedOneIsSaved() {
        ProStore.shared.setOwnedForTesting([])
        let session = LookSession()
        let saved = session.saved
        session.select(.heat(.lava))
        XCTAssertEqual(session.current, .heat(.lava))
        XCTAssertEqual(session.saved, saved, "a look that was not bought must not be saved")
        session.stopTrying()
        XCTAssertNil(session.trying)
        XCTAssertEqual(session.current, saved)

        ProStore.shared.setOwnedForTesting([.heat])
        session.select(.heat(.lava))
        XCTAssertNil(session.trying)
        XCTAssertEqual(session.saved, .heat(.lava))
    }

    func testOwnColorsAreKeptAndRemoved() {
        let mine = DepthLook.myDuo(CustomDuo(far: RGB(hex: 0x102080), near: RGB(hex: 0xFFC0A0)))
        ProStore.shared.setOwnedForTesting([])
        let session = LookSession()
        session.reload()
        XCTAssertFalse(session.keep(mine), "keeping a color needs its pack")

        ProStore.shared.setOwnedForTesting([.duo])
        XCTAssertTrue(session.keep(mine))
        XCTAssertEqual(session.saved, mine)
        XCTAssertEqual(session.custom.all, [mine])
        session.remove(mine)
        XCTAssertTrue(session.custom.all.isEmpty)
        XCTAssertNotEqual(session.saved, mine)
    }

    func testEveryLookHasANameAColorAndARamp() {
        let traits = UITraitCollection(userInterfaceStyle: .dark)
        let mine: [DepthLook] = [.myTint(CustomTint(color: RGB(hex: 0x33AAFF))),
                                 .myDuo(CustomDuo(far: RGB(hex: 0x000080), near: RGB(hex: 0xFF8800)))]
        for look in DepthLook.builtIn + mine {
            XCTAssertFalse(look.name.isEmpty, look.id)
            XCTAssertGreaterThan(look.singleColor.cgColor.alpha, 0, look.id)
            XCTAssertGreaterThanOrEqual(look.ramp(for: traits).stops.count, 2, look.id)
        }
    }

    func testEverySampleScanPaintsInALook() {
        let traits = UITraitCollection(userInterfaceStyle: .dark)
        for scan in SampleScan.allCases {
            XCTAssertEqual(scan.pixels.count, SampleScan.width * SampleScan.height, scan.rawValue)
            XCTAssertNotNil(SampleScan.disparity(scan.pixels), scan.rawValue)
            let image = ScanPainter.image(scan, .duo(.miami), traits)
            XCTAssertEqual(image?.cgImage?.width, SampleScan.width, scan.rawValue)
            XCTAssertTrue(image === ScanPainter.image(scan, .duo(.miami), traits), "painted once, then kept")
        }
        XCTAssertNil(SampleScan.disparity([0]))
        XCTAssertNil(ScanPainter.image(rgba: [0], width: 2, height: 2))
    }
}
