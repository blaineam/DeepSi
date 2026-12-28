//
//  LookMixer.swift
//  Deepsi
//
//  Mixing a tint or a dual tone, on a real-looking scan. Free to play with;
//  keeping the result needs the pack.
//

import SwiftUI

struct LookMixer: View {
    let start: MixerStart
    @ObservedObject private var session = LookSession.shared
    @ObservedObject private var store = ProStore.shared
    @State private var tint = RGB(hex: 0x8F5BFF)
    @State private var far = RGB(hex: 0x1C2BD9)
    @State private var near = RGB(hex: 0xFF5FB0)
    @State private var scan: SampleScan = .dog
    @State private var isFull = false
    @State private var offer: StoreOffer?
    @Environment(\.dismiss) private var dismiss

    /// Bright, clean starting points; the color well has every other color.
    private static let swatches: [UInt32] = [
        0xFF3B5C, 0xFF6B4A, 0xFFB38A, 0xFFE8F3, 0xFF5FB0, 0xC44BFF, 0x8F5BFF, 0x4A3BFF, 0x1C2BD9, 0x0A2470, 0x1B9CFF, 0x35E0FF, 0x2EE6D6,
    ]

    private var pack: Unlock { start == .duo ? .duo : .tint }
    private var look: DepthLook {
        start == .duo ? .myDuo(CustomDuo(id: Self.draft, far: far, near: near)) : .myTint(CustomTint(id: Self.draft, color: tint))
    }
    private static let draft = UUID()

    var body: some View {
        NavigationStack {
            // The sheet is short on iPad: the picture gives up height so both rows of colors stay above Save.
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 22) {
                        preview(height: previewHeight(in: space.size.height))
                        if start == .duo {
                            well("Far", $far, identifier: "MixerFar")
                            Button { swap(&far, &near) } label: { Label("Swap", systemImage: "arrow.up.arrow.down") }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("MixerSwap")
                            well("Near", $near, identifier: "MixerNear")
                            if CustomDuo(far: far, near: near).isHardToRead {
                                Label("These colors are close, so depth will be hard to see.", systemImage: "eye.slash")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        } else {
                            well("Color", $tint, identifier: "MixerColor")
                        }
                        if isFull {
                            Text("You have 24 saved. Delete one to save another.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle(start == .duo ? Text("Dual Tone") : Text("Your Tint"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("MixerCancel")
                }
            }
        }
        .presentationDetents([.large])
        .sheet(item: $offer) { offer in ProSheet(first: offer.first) }
    }

    private func previewHeight(in available: CGFloat) -> CGFloat {
        let controls: CGFloat = start == .duo ? 330 : 170
        return min(380, max(150, available - controls))
    }

    private func preview(height: CGFloat) -> some View {
        ScanPreview(scan: scan, look: look)
            // A short picture gets wider than 4:5, so the scan switcher always fits on it and the corners stay round.
            .frame(width: max(height * 0.8, 260), height: height)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(alignment: .bottom) {
                Picker("Scan", selection: $scan) {
                    Image(systemName: "dog.fill").tag(SampleScan.dog).accessibilityLabel(Text("Dog"))
                    Image(systemName: "figure.wave").tag(SampleScan.wave).accessibilityLabel(Text("Person waving"))
                    Image(systemName: "tent.fill").tag(SampleScan.camp).accessibilityLabel(Text("Campsite"))
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)
                .padding(12)
            }
    }

    private func well(_ title: LocalizedStringKey, _ color: Binding<RGB>, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ColorPicker(selection: color.asColor, supportsOpacity: false) {
                Text(title).font(.headline)
            }
            .accessibilityIdentifier(identifier)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Self.swatches, id: \.self) { hex in
                        let swatch = RGB(hex: hex)
                        Button { color.wrappedValue = swatch } label: {
                            Circle()
                                .fill(Color(uiColor: UIColor(swatch)))
                                .frame(width: 36, height: 36)
                                .overlay { Circle().strokeBorder(.primary.opacity(color.wrappedValue == swatch ? 0.9 : 0.15), lineWidth: color.wrappedValue == swatch ? 3 : 1) }
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: swatch.hexString))
                        .accessibilityAddTraits(color.wrappedValue == swatch ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var saveBar: some View {
        Button {
            if store.has(pack) { save() } else { offer = StoreOffer(first: pack) }
        } label: {
            Group {
                if store.has(pack) { Text("Save") }
                else if let price = store.prices[pack] { Text("Keep it with \(pack.displayName), \(price)") }
                else { Text("See the pack") }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .accessibilityIdentifier("MixerSave")
    }

    private func save() {
        let kept: DepthLook = start == .duo ? .myDuo(CustomDuo(far: far, near: near)) : .myTint(CustomTint(color: tint))
        if session.keep(kept) { dismiss() } else { isFull = true }
    }
}

private extension Binding where Value == RGB {
    /// The system color well works in SwiftUI colors; ours are plain sRGB numbers, so they save and test easily.
    var asColor: Binding<Color> {
        Binding<Color>(
            get: { Color(uiColor: UIColor(wrappedValue)) },
            set: { wrappedValue = RGB(UIColor($0)) })
    }
}
