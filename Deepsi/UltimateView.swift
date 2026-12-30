//
//  UltimateView.swift
//  Deepsi
//
//  Ultimate Lifetime: the one-time purchase that opens everything in DeepSi
//  and in the owner's other apps and games. A card at the end of the store
//  leads to a screen that says what it is, what it costs and what it isn't.
//  Neither shows until the App Store lists the product or it is owned.
//

import SwiftUI
#if canImport(MillerSuite)
import MillerSuite
#endif

/// Four scans in four looks, side by side.
private struct ScanBand: View {
    static let tiles: [(scan: SampleScan, look: DepthLook)] = [
        (.wave, .heat(.ultraviolet)), (.dog, .duo(.miami)), (.camp, .heat(.arctic)), (.room, .duo(.lagoon)),
    ]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.tiles.indices, id: \.self) { ScanPreview(scan: Self.tiles[$0].scan, look: Self.tiles[$0].look) }
        }
        .accessibilityHidden(true)
    }
}

/// The way in, after everything DeepSi sells on its own.
struct UltimateCard: View {
    let open: () -> Void
    @ObservedObject private var store = ProStore.shared

    var body: some View {
        if store.lifetimePrice != nil || store.ownsLifetime {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    ScanBand().frame(height: 96)
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Ultimate Lifetime").font(.title3.weight(.heavy))
                            Text("One payment. Every app and game, for good.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if store.ownsLifetime {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if let price = store.lifetimePrice {
                            Text(price).font(.headline)
                        }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .padding(16)
                }
                .background(.background.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("StoreUltimate")
        }
    }
}

struct UltimateView: View {
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://www.wemiller.com/privacy/")!

    @ObservedObject private var store = ProStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScanBand()
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ultimate Lifetime")
                        .font(.largeTitle.weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("UltimateTitle")
                    Text("One payment. Every app and game, for good.").font(.title3).foregroundStyle(.secondary)
                }
                point("camera.filters", 0x1AA7E0, "All of DeepSi", "Pro, Heat Vision, Dual Tone and Custom Tints.")
                point("square.grid.2x2.fill", 0x7D4DF0, "The whole Miller Suite and Player Won",
                      "The paid features of every app and game in both, including ones added later.")
                point("infinity", 0xE0408F, "Nothing to cancel",
                      "One payment, no subscription. On another device, open DeepSi there once and your other apps unlock too.")
                notes
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("UltimateList")
        .navigationBarTitleDisplayMode(.inline)
        // The price and the button stay in view however long the text runs.
        .safeAreaInset(edge: .bottom) { purchase }
    }

    private func point(_ symbol: String, _ color: UInt32, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color(uiColor: UIColor(RGB(hex: color))), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.ownsLifetime {
                if store.isSuiteMember {
                    Text("A Miller Suite subscription you already have keeps renewing until you cancel it in your Apple Account settings.")
                        .accessibilityIdentifier("UltimateSubscriberNote")
                }
                Text("Bought it in another app? Open that app once on this device and DeepSi unlocks too.")
                Button("Restore Purchase") { Task { await store.restore() } }
                    .disabled(store.isWorking)
                    .accessibilityIdentifier("UltimateRestoreButton")
                #if canImport(MillerSuite)
                // Apple's own sheet: how a gifted code is used.
                Button { Task { await SuiteOfferCode.present() } } label: { Label("Redeem offer code", systemImage: "gift") }
                    .accessibilityIdentifier("UltimateRedeemButton")
                #endif
            }
            Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the free app stays free either way.")
                .accessibilityIdentifier("UltimateSupportNote")
            HStack(spacing: 18) {
                Link("Terms of Use", destination: Self.termsURL)
                Link("Privacy Policy", destination: Self.privacyURL)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var purchase: some View {
        VStack(spacing: 8) {
            if let message = store.message {
                Text(message).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("UltimateMessage")
            }
            if store.ownsLifetime {
                Label("Ultimate Lifetime is yours. Thank you.", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("UltimateOwned")
            } else {
                Button { Task { await store.buyLifetime() } } label: {
                    Group {
                        if store.isBuyingLifetime { ProgressView().tint(.white) }
                        else if let price = store.lifetimePrice { Text("Buy for \(price)") }
                        else { Text("Unlock") }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(uiColor: UIColor(RGB(hex: 0x7D4DF0))))
                .controlSize(.large)
                .disabled(store.isWorking || store.lifetimePrice == nil)
                .accessibilityIdentifier("UltimateBuyButton")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}
