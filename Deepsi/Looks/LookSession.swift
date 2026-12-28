//
//  LookSession.swift
//  Deepsi
//
//  The look on screen: the saved one, or one being tried in the picker.
//

import Combine
import UIKit

@MainActor
final class LookSession: ObservableObject {
    static let shared = LookSession()

    /// A look being tried before buying or saving. Shown live, never saved, and gone when the picker closes.
    @Published private(set) var trying: DepthLook?
    @Published private(set) var custom: CustomLooks = DeepsiSettings.customLooks
    /// Screenshot scenes start on a look of their own until someone picks another.
    private var pickedInScene = false

    /// What the live view shows now.
    var current: DepthLook { trying ?? saved }

    var saved: DepthLook {
        if let scene = ScreenshotMode.scene, !pickedInScene { return scene.look }
        return LookRules.resolve(savedID: DeepsiSettings.lookID, savedTheme: DeepsiSettings.colorTheme,
                                 custom: custom, owned: ProStore.shared.owned)
    }

    /// Switches to a look and remembers it; one that isn't unlocked is only tried. `tellLiveView` is false when the
    /// live view is the one asking (a swipe).
    func select(_ look: DepthLook, tellLiveView: Bool = true) {
        guard LookRules.isUnlocked(look, owned: ProStore.shared.owned) else { return attempt(look) }
        objectWillChange.send()
        trying = nil
        pickedInScene = true
        DeepsiSettings.save(look)
        if tellLiveView { announce() }
    }

    func attempt(_ look: DepthLook) {
        trying = look
        announce()
    }

    func stopTrying() {
        guard trying != nil else { return }
        trying = nil
        announce()
    }

    /// Saves someone's own color and switches to it. False when their list is full.
    @discardableResult
    func keep(_ look: DepthLook) -> Bool {
        guard LookRules.isUnlocked(look, owned: ProStore.shared.owned), custom.save(look) else { return false }
        DeepsiSettings.customLooks = custom
        select(look)
        return true
    }

    func remove(_ look: DepthLook) {
        custom.remove(look)
        DeepsiSettings.customLooks = custom
        announce()
    }

    /// Settings changed elsewhere (Shortcuts, tests).
    func reload() { custom = DeepsiSettings.customLooks }

    private func announce() {
        objectWillChange.send()
        NotificationCenter.default.post(name: DeepsiSettings.colorThemeChangedNotification, object: nil)
    }
}

extension DepthLook {
    /// The one color of a theme or custom tint, for the original colorize path.
    var singleColor: UIColor {
        switch self {
        case .theme(let theme): theme.uiColor
        case .myTint(let tint): UIColor(tint.color)
        case .heat(let heat): UIColor(heat.ramp.color(at: 0.8))
        case .duo(let duo): UIColor(duo.near)
        case .myDuo(let duo): UIColor(duo.near)
        }
    }

    var name: String {
        switch self {
        case .theme(let theme): theme.localizedName
        case .heat(let heat): heat.displayName
        case .duo(let duo): duo.displayName
        case .myTint: String(localized: "My Tint")
        case .myDuo: String(localized: "My Dual Tone")
        }
    }

    /// Far-to-near colors for previews. Single colors fade in from the background of `traits`.
    func ramp(for traits: UITraitCollection) -> ColorRamp {
        fixedRamp ?? .tint(RGB(singleColor.resolvedColor(with: traits)),
                           background: RGB(UIColor.systemBackground.resolvedColor(with: traits)))
    }
}

extension DepthColorTheme {
    var localizedName: String {
        switch self {
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .mint: String(localized: "Mint")
        case .cyan: String(localized: "Cyan")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .fill: String(localized: "Fill")
        case .brown: String(localized: "Brown")
        case .gray: String(localized: "Gray")
        case .darkGray: String(localized: "Dark Gray")
        }
    }
}

extension HeatLook {
    var displayName: String {
        switch self {
        case .ironbow: String(localized: "Ironbow")
        case .whiteHot: String(localized: "White Hot")
        case .blackHot: String(localized: "Black Hot")
        case .lava: String(localized: "Lava")
        case .arctic: String(localized: "Arctic")
        case .ultraviolet: String(localized: "Ultraviolet")
        case .spectrum: String(localized: "Spectrum")
        case .nightScope: String(localized: "Night Scope")
        }
    }
}

extension DuoPreset {
    var displayName: String {
        switch self {
        case .miami: String(localized: "Miami")
        case .lagoon: String(localized: "Lagoon")
        case .sunset: String(localized: "Sunset")
        case .candy: String(localized: "Candy")
        case .glacier: String(localized: "Glacier")
        case .neon: String(localized: "Neon")
        case .berry: String(localized: "Berry")
        case .daybreak: String(localized: "Daybreak")
        }
    }
}

extension UIColor {
    convenience init(_ c: RGB) { self.init(red: c.red, green: c.green, blue: c.blue, alpha: 1) }
}

extension RGB {
    /// sRGB channels of a color, over black where it is see-through (the Fill theme is).
    init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(Double(r * a), Double(g * a), Double(b * a))
    }
}
