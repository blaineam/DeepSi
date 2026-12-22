//
//  ProSheet.swift
//  Deepsi
//
//  The one place DeepSi asks for money: what Pro adds, one price, restore.
//

import SwiftUI
import StoreKit

struct ProSheet: View {
    @Binding var isPresented: Bool
    @ObservedObject private var store = ProStore.shared

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 20) {
                Text("DeepSi Pro")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier("ProTitle")
                VStack(alignment: .leading, spacing: 14) {
                    row("paintpalette", "All 12 color themes", "Swipe through every color. Blue, Green and Red stay free.")
                    row("video", "Depth video with sound", "Hold the shutter to record. Depth photos stay free.")
                    row("wand.and.sparkles", "Shortcuts", "Use every theme and video in your automations.")
                }
                Text("One purchase, yours on every device signed in to your Apple Account. No subscription.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Pro is completely optional. DeepSi is one of more than 24 apps maintained by one person in his spare time, and they don't earn enough to live on. Your support funds new features and the fixes each new device and software update requires. If you find DeepSi useful, it is appreciated, and the free app stays free either way.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("ProSupportNote")
                Spacer()
                if store.isPro {
                    Label("DeepSi Pro is unlocked", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                        .accessibilityIdentifier("ProUnlocked")
                } else {
                    Button {
                        Task { await store.buy() }
                    } label: {
                        Text(buyTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(store.isWorking || store.product == nil)
                    .accessibilityIdentifier("ProBuyButton")
                    Button("Restore Purchase") { Task { await store.restore() } }
                        .frame(maxWidth: .infinity)
                        .disabled(store.isWorking)
                        .accessibilityIdentifier("ProRestoreButton")
                }
                if let message = store.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding()
            .navigationBarItems(trailing: Button("Done") { isPresented = false }.accessibilityIdentifier("ProDoneButton"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .task { await store.refresh() }
        .onAppear { PlansOffer.center.plansOpened() }
    }

    private var buyTitle: String {
        if let price = store.product?.displayPrice {
            return String(localized: "Unlock DeepSi Pro for \(price)")
        }
        return String(localized: "Unlock DeepSi Pro")
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 34).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
