//
//  DepthLook.swift
//  Deepsi
//
//  Every way DeepSi can color depth: the 12 original themes, the Heat Vision
//  and Dual Tone presets, and the colors someone mixed themselves. Also the
//  pure rules for what each one needs and where a swipe goes next.
//

import Foundation

// MARK: - What can be bought

/// The one-time purchases. Raw values end the App Store product ids, so they never change.
enum Unlock: String, CaseIterable, Identifiable {
    /// $3.99: the nine extra themes, depth video, Shortcuts.
    case pro
    /// $1.99 each.
    case heat, duo, tint

    var id: String { rawValue }

    static let packs: [Unlock] = [.heat, .duo, .tint]

    var productID: String {
        self == .pro ? "com.blainemiller.Deepsi.pro" : "com.blainemiller.Deepsi.pack.\(rawValue)"
    }

    static func unlock(forProductID id: String) -> Unlock? { allCases.first { $0.productID == id } }
}

// MARK: - Presets

/// Heat Vision: thermal-camera and night-scope coloring. DeepSi measures distance, not temperature, so "hot" is near.
enum HeatLook: String, CaseIterable {
    case ironbow, whiteHot, blackHot, lava, arctic, ultraviolet, spectrum, nightScope

    private static func thermal(_ hexes: [UInt32]) -> ColorRamp { ColorRamp(hexes, range: 0.12...1, spread: 0.85) }

    var ramp: ColorRamp {
        switch self {
        case .ironbow: Self.thermal([0x05010F, 0x2A0A6E, 0x8A139C, 0xDA2C78, 0xFF6A3A, 0xFFB52E, 0xFFFBE6])
        case .whiteHot: Self.thermal([0x05070A, 0x3A4048, 0x8C949E, 0xD9DEE4, 0xFFFFFF])
        case .blackHot: Self.thermal([0xF7F9FB, 0xC3C9D1, 0x7C848F, 0x31363E, 0x05070A])
        case .lava: Self.thermal([0x0B0106, 0x5A0622, 0xC2122C, 0xFF4326, 0xFF9A3C, 0xFFF0CF])
        case .arctic: Self.thermal([0x020417, 0x0B2A86, 0x1B78F2, 0x4FD8FF, 0xF1FDFF])
        case .ultraviolet: Self.thermal([0x07001C, 0x35109A, 0x7F35FF, 0xE65CFF, 0xFFE6FC])
        case .spectrum: Self.thermal([0x140746, 0x4A25EA, 0x149DFF, 0x20E3CE, 0xFFE652, 0xFF6A3D, 0xFFFFFF])
        case .nightScope: Self.thermal([0x000B06, 0x00522F, 0x14D66B, 0xD2FFE2])
        }
    }
}

/// Dual Tone: one color for what is far, another for what is near.
enum DuoPreset: String, CaseIterable {
    case miami, lagoon, sunset, candy, glacier, neon, berry, daybreak

    var far: RGB {
        switch self {
        case .miami: RGB(hex: 0x2A1BB8)
        case .lagoon: RGB(hex: 0x0A2470)
        case .sunset: RGB(hex: 0x3A0CA3)
        case .candy: RGB(hex: 0x3557FF)
        case .glacier: RGB(hex: 0x0B2FA8)
        case .neon: RGB(hex: 0x16005F)
        case .berry: RGB(hex: 0x2C0550)
        case .daybreak: RGB(hex: 0x3A6BFF)
        }
    }

    var near: RGB {
        switch self {
        case .miami: RGB(hex: 0xFF4FA8)
        case .lagoon: RGB(hex: 0x3FF3E2)
        case .sunset: RGB(hex: 0xFF6B4A)
        case .candy: RGB(hex: 0xFF9BE0)
        case .glacier: RGB(hex: 0xEAF7FF)
        case .neon: RGB(hex: 0x00E1FF)
        case .berry: RGB(hex: 0xFF3B74)
        case .daybreak: RGB(hex: 0xFFC0A6)
        }
    }

    var ramp: ColorRamp { ColorRamp.dual(far: far, near: near) }
}

extension ColorRamp {
    static func dual(far: RGB, near: RGB) -> ColorRamp {
        ColorRamp(stops: [Stop(at: 0, color: far), Stop(at: 1, color: near)], mix: .vivid, range: 0.14...0.92, spread: 0.95)
    }

    /// The original themes and custom tints: the system background fading into one color.
    static func tint(_ color: RGB, background: RGB) -> ColorRamp {
        ColorRamp(stops: [Stop(at: 0, color: background), Stop(at: 1, color: color)], mix: .plain)
    }
}

// MARK: - Someone's own colors

struct CustomTint: Hashable, Codable, Identifiable {
    var id = UUID()
    var color: RGB
}

struct CustomDuo: Hashable, Codable, Identifiable {
    var id = UUID()
    var far: RGB
    var near: RGB

    /// Two colors this alike in lightness and hue leave nothing to see, so the editor says so.
    var isHardToRead: Bool {
        let p = Oklab(far), q = Oklab(near)
        let d = ((p.l - q.l) * (p.l - q.l) + (p.a - q.a) * (p.a - q.a) + (p.b - q.b) * (p.b - q.b)).squareRoot()
        return d < 0.18
    }
}

// MARK: - A look

enum DepthLook: Hashable, Identifiable {
    case theme(DepthColorTheme)
    case heat(HeatLook)
    case duo(DuoPreset)
    case myTint(CustomTint)
    case myDuo(CustomDuo)

    var id: String {
        switch self {
        case .theme(let t): "theme.\(t.rawValue)"
        case .heat(let h): "heat.\(h.rawValue)"
        case .duo(let d): "duo.\(d.rawValue)"
        case .myTint(let t): "mytint.\(t.id.uuidString)"
        case .myDuo(let d): "myduo.\(d.id.uuidString)"
        }
    }

    /// What it needs, or nil when everyone has it.
    var unlock: Unlock? {
        switch self {
        case .theme(let t): ProAccess.isFree(t) ? nil : .pro
        case .heat: .heat
        case .duo, .myDuo: .duo
        case .myTint: .tint
        }
    }

    /// A look with its own whole ramp, whatever the background. Nil for a single color over the system background.
    var fixedRamp: ColorRamp? {
        switch self {
        case .heat(let h): h.ramp
        case .duo(let d): d.ramp
        case .myDuo(let d): .dual(far: d.far, near: d.near)
        case .theme, .myTint: nil
        }
    }

    static let builtIn: [DepthLook] = DepthColorTheme.allCases.map(DepthLook.theme)
        + HeatLook.allCases.map(DepthLook.heat) + DuoPreset.allCases.map(DepthLook.duo)
}

/// The colors someone saved. At most `limit` of each, newest last.
struct CustomLooks: Equatable, Codable {
    static let limit = 24
    var tints: [CustomTint] = []
    var duos: [CustomDuo] = []

    var all: [DepthLook] { tints.map(DepthLook.myTint) + duos.map(DepthLook.myDuo) }

    /// Adds or replaces (same id). False when the list is full.
    mutating func save(_ look: DepthLook) -> Bool {
        switch look {
        case .myTint(let t):
            if let i = tints.firstIndex(where: { $0.id == t.id }) { tints[i] = t; return true }
            guard tints.count < Self.limit else { return false }
            tints.append(t); return true
        case .myDuo(let d):
            if let i = duos.firstIndex(where: { $0.id == d.id }) { duos[i] = d; return true }
            guard duos.count < Self.limit else { return false }
            duos.append(d); return true
        case .theme, .heat, .duo: return false
        }
    }

    mutating func remove(_ look: DepthLook) {
        tints.removeAll { DepthLook.myTint($0) == look }
        duos.removeAll { DepthLook.myDuo($0) == look }
    }
}

// MARK: - Rules

enum LookRules {
    /// Swipe order: themes, Heat Vision, Dual Tone, then their own.
    static func order(custom: CustomLooks) -> [DepthLook] { DepthLook.builtIn + custom.all }

    static func isUnlocked(_ look: DepthLook, owned: Set<Unlock>) -> Bool {
        guard let needs = look.unlock else { return true }
        return owned.contains(needs)
    }

    enum Step: Equatable {
        case move(to: DepthLook)
        /// Someone who has bought nothing swiped past the last free theme: show what there is instead of wrapping.
        case offer
    }

    static func step(from current: DepthLook, forward: Bool, custom: CustomLooks, owned: Set<Unlock>) -> Step {
        let list = order(custom: custom).filter { isUnlocked($0, owned: owned) }
        guard let first = list.first else { return .move(to: current) }
        // The current look is locked (a refund): land on the first one they have.
        guard let index = list.firstIndex(of: current) else { return .move(to: first) }
        let next = forward ? index + 1 : index - 1
        if list.indices.contains(next) { return .move(to: list[next]) }
        return owned.isEmpty ? .offer : .move(to: list[(next + list.count) % list.count])
    }

    /// The look for a saved id. A look that is gone or locked falls back to the saved theme, or to a free one,
    /// without forgetting the choice.
    static func resolve(savedID: String?, savedTheme: DepthColorTheme, custom: CustomLooks, owned: Set<Unlock>) -> DepthLook {
        if let savedID, let saved = order(custom: custom).first(where: { $0.id == savedID }), isUnlocked(saved, owned: owned) {
            return saved
        }
        let theme = DepthLook.theme(savedTheme)
        return isUnlocked(theme, owned: owned) ? theme : .theme(ProAccess.freeThemes.first ?? .blue)
    }
}
