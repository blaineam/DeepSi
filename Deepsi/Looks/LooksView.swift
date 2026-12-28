//
//  LooksView.swift
//  Deepsi
//
//  Every look on one half-height sheet, with the live view recoloring behind
//  it. A locked look can be tried live; keeping it is what costs money.
//

import SwiftUI

struct LooksView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var session = LookSession.shared
    @ObservedObject private var store = ProStore.shared
    @State private var detent: PresentationDetent = .fraction(0.55)
    @State private var mixing: MixerStart?
    @State private var offer: StoreOffer?

    private enum LookGroup: Hashable {
        case themes, heat, duo, tint

        init(_ look: DepthLook) {
            switch look {
            case .theme: self = .themes
            case .heat: self = .heat
            case .duo, .myDuo: self = .duo
            case .myTint: self = .tint
            }
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 84, maximum: 130), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy: iPhone can only jump to a section that is already laid out.
                    VStack(alignment: .leading, spacing: 26) {
                        section("Themes", DepthColorTheme.allCases.map(DepthLook.theme), scan: .wave).id(LookGroup.themes)
                        section("Heat Vision", HeatLook.allCases.map(DepthLook.heat), scan: .wave).id(LookGroup.heat)
                        section("Dual Tone", DuoPreset.allCases.map(DepthLook.duo) + session.custom.duos.map(DepthLook.myDuo),
                                scan: .dog, add: .duo).id(LookGroup.duo)
                        section("Your Tints", session.custom.tints.map(DepthLook.myTint), scan: .dog, add: .tint).id(LookGroup.tint)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
                // Opens where the current look is, not always at the top.
                .task {
                    guard LookGroup(session.current) != .themes else { return }
                    try? await Task.sleep(for: .milliseconds(60))  // the sheet settles on its height first
                    proxy.scrollTo(LookGroup(session.current), anchor: .top)
                }
            }
            .accessibilityIdentifier("LooksGrid")
            .safeAreaInset(edge: .bottom) { if let trying = session.trying, let pack = trying.unlock { tryingBar(trying, pack) } }
            .navigationTitle("Looks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isPresented = false }.accessibilityIdentifier("LooksDoneButton")
                }
            }
        }
        .presentationDetents([.fraction(0.55), .large], selection: $detent)
        .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.55)))
        .presentationDragIndicator(.visible)
        // A swipe scrolls the looks. Left to resize the sheet, iPad only nudged it and sprang back, so the list never moved.
        .presentationContentInteraction(.scrolls)
        .sheet(item: $mixing) { start in LookMixer(start: start) }
        .sheet(item: $offer) { offer in ProSheet(first: offer.first) }
        .task {
            if ScreenshotMode.scene == .mixer { mixing = .duo }
            await store.refresh()
        }
        .onChange(of: store.owned) { keepTriedLookIfBought() }
    }

    /// Bought what they were trying: that is now their look.
    private func keepTriedLookIfBought() {
        if let trying = session.trying, LookRules.isUnlocked(trying, owned: store.owned) { session.select(trying) }
    }

    // MARK: Sections

    private func section(_ title: LocalizedStringKey, _ looks: [DepthLook], scan: SampleScan, add: MixerStart? = nil) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                ForEach(looks) { look in tile(look, scan: scan) }
                if let add { mixTile(add) }
            }
        }
    }

    private func tile(_ look: DepthLook, scan: SampleScan) -> some View {
        let unlocked = LookRules.isUnlocked(look, owned: store.owned)
        let selected = session.current == look
        return Button { session.select(look) } label: {
            VStack(spacing: 6) {
                ScanPreview(scan: scan, look: look)
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topTrailing) { if !unlocked { lock } }
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.white.opacity(0.12)), lineWidth: selected ? 3 : 1)
                    }
                Text(look.name)
                    .font(.caption.weight(selected ? .bold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(look.name))
        .accessibilityValue(unlocked ? Text(verbatim: "") : Text("Locked"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("Look.\(look.id)")
        .contextMenu {
            if case .myTint = look { removeButton(look) }
            if case .myDuo = look { removeButton(look) }
        }
    }

    private func removeButton(_ look: DepthLook) -> some View {
        Button(role: .destructive) { session.remove(look) } label: { Label("Delete", systemImage: "trash") }
    }

    private var lock: some View {
        Image(systemName: "lock.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(6)
            .background(.black.opacity(0.5), in: Circle())
            .padding(6)
    }

    private func mixTile(_ start: MixerStart) -> some View {
        Button { mixing = start } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.quaternary)
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .overlay { Image(systemName: "plus").font(.title2.weight(.semibold)) }
                Text("Mix your own").font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(start == .duo ? Text("Mix a dual tone") : Text("Mix a tint"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(start == .duo ? "MixDuoButton" : "MixTintButton")
    }

    // MARK: Trying a locked look

    private func tryingBar(_ look: DepthLook, _ pack: Unlock) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Trying \(look.name)").font(.subheadline.weight(.bold))
                Text(pack.displayName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button { offer = StoreOffer(first: pack) } label: {
                if let price = store.prices[pack] { Text("Get it for \(price)") } else { Text("See the pack") }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("TryingBuyButton")
        }
        .padding(.leading, 18)
        .padding([.trailing, .vertical], 12)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("TryingBar")
    }
}

/// What the mixer opens on.
enum MixerStart: String, Identifiable {
    case tint, duo
    var id: String { rawValue }
}
