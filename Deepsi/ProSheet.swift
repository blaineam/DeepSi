//
//  ProSheet.swift
//  Deepsi
//
//  The one place DeepSi asks for money: DeepSi Pro and the look packs, each
//  shown as what it does to a scan, each bought once.
//

import SwiftUI
import StoreKit

/// Opens the store on one thing.
struct StoreOffer: Identifiable, Equatable {
    var first: Unlock
    /// Straight to Ultimate Lifetime's own screen.
    var opensUltimate = false
    var id: String { opensUltimate ? "ultimate" : first.rawValue }
}

extension Unlock {
    var displayName: String {
        switch self {
        case .pro: String(localized: "DeepSi Pro")
        case .heat: String(localized: "Heat Vision")
        case .duo: String(localized: "Dual Tone")
        case .tint: String(localized: "Custom Tints")
        }
    }

    var summary: String {
        switch self {
        case .pro: String(localized: "Hold the shutter to record depth video with sound, and swipe through all 12 color themes.")
        case .heat: String(localized: "Eight thermal and night-scope looks. Near glows, far cools down.")
        case .duo: String(localized: "One color far, another near. Eight ready-made pairs, and a mixer for your own.")
        case .tint: String(localized: "Pick any color there is and swipe to it like a theme. Save up to 24.")
        }
    }

    var symbol: String {
        switch self {
        case .pro: "video.fill"
        case .heat: "flame.fill"
        case .duo: "circle.lefthalf.filled"
        case .tint: "eyedropper.halffull"
        }
    }

    /// Looks the card fades through.
    var showcase: [DepthLook] {
        switch self {
        case .pro: [.theme(.cyan), .theme(.purple), .theme(.mint), .theme(.orange)]
        case .heat: [.heat(.ironbow), .heat(.arctic), .heat(.lava), .heat(.ultraviolet), .heat(.whiteHot)]
        case .duo: [.duo(.miami), .duo(.lagoon), .duo(.sunset), .duo(.neon), .duo(.berry)]
        case .tint: [0x8F5BFF, 0xFF4F9A, 0x2EE6D6, 0xFF6B4A].map { .myTint(CustomTint(id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!, color: RGB(hex: $0))) }
        }
    }

    var scan: SampleScan {
        switch self {
        case .pro, .heat: .wave
        case .duo, .tint: .dog
        }
    }

    /// Color chips under the picture.
    var strip: [DepthLook] {
        switch self {
        // The bright ones; the darkest three only look like empty chips this small.
        case .pro: [.orange, .yellow, .mint, .cyan, .purple, .gray].map(DepthLook.theme)
        case .heat: HeatLook.allCases.map(DepthLook.heat)
        case .duo: DuoPreset.allCases.map(DepthLook.duo)
        case .tint: []
        }
    }

    var accent: RGB {
        switch self {
        case .pro: RGB(hex: 0x1AA7E0)
        case .heat: RGB(hex: 0xE8432E)
        case .duo: RGB(hex: 0xE0408F)
        case .tint: RGB(hex: 0x7D4DF0)
        }
    }
}

struct ProSheet: View {
    let first: Unlock
    @State private var showsUltimate: Bool

    init(first: Unlock = .pro, opensUltimate: Bool = false) {
        self.first = first
        _showsUltimate = State(initialValue: opensUltimate)
    }

    @ObservedObject private var store = ProStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var width

    /// What was tapped leads; the rest keep their order.
    private var order: [Unlock] { [first] + Unlock.allCases.filter { $0 != first } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if width == .regular {
                        // Plain rows, not lazy ones, so every card is in the accessibility tree.
                        ForEach([0, 2], id: \.self) { row in
                            HStack(alignment: .top, spacing: 16) { ForEach(order[row..<row + 2]) { card($0) } }
                        }
                    } else {
                        ForEach(order) { card($0) }
                    }
                    UltimateCard { showsUltimate = true }
                    footer
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("StoreList")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("ProDoneButton")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showsUltimate) { UltimateView() }
        }
        .task { await store.refresh() }
        .onAppear { PlansOffer.center.plansOpened() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("See depth your way")
                .font(.largeTitle.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("ProTitle")
            Text("The live view, depth photos, the gallery and the Red, Green and Blue themes are free. Everything here is bought once.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if store.isSuiteMember {
                Label("Included with your Miller Suite", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    .accessibilityIdentifier("SuiteIncluded")
            } else if store.isEarlierInstall {
                Label("You had DeepSi before Pro, so Pro is yours. Thank you.", systemImage: "heart.fill")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("ProThanks")
            }
        }
        .padding(.top, 4)
    }

    // MARK: Cards

    private func card(_ item: Unlock) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScanSlideshow(scan: item.scan, looks: item.showcase)
                .frame(height: 210)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 90).allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    Label(item.displayName, systemImage: item.symbol)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.55), radius: 6, y: 1)
                        .padding(16)
                }
            VStack(alignment: .leading, spacing: 14) {
                Text(item.summary).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                strip(item)
                buy(item)
            }
            .padding(16)
        }
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 1) }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("StoreCard.\(item.rawValue)")
    }

    @ViewBuilder
    private func strip(_ item: Unlock) -> some View {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        Group {
            if item.strip.isEmpty {
                // Any color at all.
                LinearGradient(colors: [0xFF3B5C, 0xFF5FB0, 0xC44BFF, 0x4A3BFF, 0x1B9CFF, 0x2EE6D6].map { Color(uiColor: UIColor(RGB(hex: $0))) },
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 28)
                    .clipShape(Capsule())
            } else {
                HStack(spacing: 5) {
                    ForEach(item.strip) { look in
                        let ramp = look.ramp(for: traits)
                        LinearGradient(colors: [0.25, 0.45, 0.65, 0.85, 1].map { Color(uiColor: UIColor(ramp.color(at: $0))) },
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func buy(_ item: Unlock) -> some View {
        if store.has(item) {
            Label("Unlocked", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("StoreUnlocked.\(item.rawValue)")
        } else {
            Button { Task { await store.buy(item) } } label: {
                Group {
                    if store.buying == item { ProgressView().tint(.white) }
                    else if let price = store.prices[item] { Text("Unlock for \(price)") }
                    else { Text("Unlock") }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(uiColor: UIColor(item.accent)))
            .controlSize(.large)
            .disabled(store.isWorking || store.prices[item] == nil)
            .accessibilityLabel(store.prices[item].map { Text("Unlock \(item.displayName) for \($0)") } ?? Text("Unlock"))
            .accessibilityIdentifier("StoreBuy.\(item.rawValue)")
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button("Restore Purchase") { Task { await store.restore() } }
                .frame(maxWidth: .infinity)
                .disabled(store.isWorking)
                .accessibilityIdentifier("ProRestoreButton")
            if let message = store.message {
                Text(message).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("StoreMessage")
            }
            Text("One purchase, yours on every device signed in to your Apple Account. No subscription.")
            Text("DeepSi Pro also lets Shortcuts use every theme and make videos. Heat Vision colors distance, not temperature.")
            Text("Pro is completely optional. DeepSi is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find DeepSi useful, it is appreciated, and the free app stays free either way.")
                .accessibilityIdentifier("ProSupportNote")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.top, 4)
    }
}
