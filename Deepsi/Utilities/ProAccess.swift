//
//  ProAccess.swift
//  Deepsi
//
//  What stays free, and who keeps everything because they came before Pro.
//  Pure decisions, unit-tested; the App Store side is in ProStore.swift.
//
//  Free: the live depth view, depth photos, the gallery and the Blue, Green
//  and Red themes. DeepSi Pro (one purchase) adds the nine other themes, depth
//  video and Shortcuts. The look packs are separate and new for everyone.
//

import Foundation

enum ProAccess {
    /// The first build that sells anything. Anyone whose original install was an earlier build had every feature
    /// of that time for free and keeps DeepSi Pro. It must be higher than every free build ever published.
    static let firstPaidBuild = 20

    /// Posted when something locked is tapped; ContentView presents the store sheet. `object` is the `Unlock` to show first.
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

    /// Everything someone may use. Earlier installs keep what existed then (Pro), never the new packs;
    /// a Miller Suite member has it all while subscribed.
    static func owned(purchased: Set<Unlock>, grandfathered: Bool, suite: Bool) -> Set<Unlock> {
        if suite { return Set(Unlock.allCases) }
        return grandfathered ? purchased.union([.pro]) : purchased
    }
}
