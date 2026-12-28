//
//  GalleryView.swift
//  Deepsi
//
//  Everything in the DeepSi album: by day, newest first, photos and videos
//  apart if wanted.
//

import SwiftUI
import Photos

/// One capture on screen. Production shows Photos assets; screenshot mode shows pictures held in memory.
struct Capture: Identifiable, Equatable {
    enum Source {
        case asset(PHAsset)
        case mock(ScreenshotMode.GalleryItem)
    }

    let id: String
    let source: Source
    let date: Date?
    let isVideo: Bool
    let duration: TimeInterval

    init(_ asset: PHAsset) {
        id = asset.localIdentifier
        source = .asset(asset)
        date = asset.creationDate
        isVideo = asset.mediaType == .video
        duration = asset.duration
    }

    init(_ item: ScreenshotMode.GalleryItem) {
        id = item.id.uuidString
        source = .mock(item)
        date = item.date
        isVideo = item.isVideo
        duration = item.duration
    }

    static func == (a: Capture, b: Capture) -> Bool { a.id == b.id }

    /// What the full screen shows, or nil when the bare screenshot rig keeps its tiles inert.
    var media: DetailMedia? {
        switch source {
        case .asset(let asset): return .asset(asset)
        case .mock(let item):
            #if DEBUG
            return UITestMode.isActive ? UITestMode.detailMedia(for: item) : nil
            #else
            return nil
            #endif
        }
    }

    var asset: PHAsset? {
        if case .asset(let asset) = source { return asset }
        return nil
    }
}

struct GalleryView: View {
    private enum Phase: Equatable { case loading, noAccess, ready }

    @Binding var isPresented: Bool
    @State private var phase: Phase = .loading
    @State private var captures: [Capture] = []
    @State private var filter: CaptureFilter = .all
    @State private var opened: Capture?
    @Environment(\.openURL) private var openURL

    private static let albumName = "DeepSi"
    private let columns = [GridItem(.adaptive(minimum: 112, maximum: 200), spacing: 3)]

    private var shown: [Capture] { captures.filter { filter.includes(isVideo: $0.isVideo) } }
    private var hasBothKinds: Bool { captures.contains { $0.isVideo } && captures.contains { !$0.isVideo } }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading: loading
                case .noAccess: noAccess
                case .ready: if captures.isEmpty { empty } else { grid }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("DeepSi Gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isPresented = false }.accessibilityIdentifier("GalleryDoneButton")
                }
            }
        }
        .sheet(item: $opened) { capture in
            CaptureBrowser(captures: shown, current: capture.id) { deleted in
                captures.removeAll { $0.id == deleted.id }
            }
        }
        .task { await load() }
    }

    // MARK: Grid

    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22, pinnedViews: []) {
                if hasBothKinds {
                    Picker("Show", selection: $filter) {
                        Text("All").tag(CaptureFilter.all)
                        Text("Photos").tag(CaptureFilter.photos)
                        Text("Videos").tag(CaptureFilter.videos)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .accessibilityIdentifier("GalleryFilter")
                }
                ForEach(CaptureDays.group(shown, date: \.date)) { day in
                    VStack(alignment: .leading, spacing: 10) {
                        dayHeader(day)
                        LazyVGrid(columns: columns, spacing: 3) {
                            ForEach(day.items) { capture in
                                CaptureTile(capture: capture)
                                    .onTapGesture { if capture.media != nil { opened = capture } }
                                    .contextMenu { if let asset = capture.asset { tileMenu(capture, asset) } }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 12)
                    }
                }
            }
            .padding(.vertical, 12)
        }
        .accessibilityIdentifier("GalleryGrid")
    }

    private func dayHeader(_ day: CaptureDay<Capture>) -> some View {
        HStack(alignment: .firstTextBaseline) {
            dayTitle(day.day)
                .font(.title3.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(day.items.count, format: .number)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
    }

    private func dayTitle(_ day: Date?) -> Text {
        guard let day else { return Text("Earlier") }
        if Calendar.current.isDateInToday(day) { return Text("Today") }
        if Calendar.current.isDateInYesterday(day) { return Text("Yesterday") }
        let sameYear = Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        return Text(day, format: sameYear ? .dateTime.weekday(.wide).month().day() : .dateTime.month().day().year())
    }

    private func tileMenu(_ capture: Capture, _ asset: PHAsset) -> some View {
        Group {
            Button { opened = capture } label: { Label("Open", systemImage: "arrow.up.left.and.arrow.down.right") }
            Button(role: .destructive) {
                Task { if await PhotoRemover.remove(asset) { captures.removeAll { $0.id == capture.id } } }
            } label: { Label("Delete", systemImage: "trash") }
        }
    }

    // MARK: Other states

    private var loading: some View {
        ProgressView("Loading photos...")
            .accessibilityIdentifier("GalleryLoading")
    }

    private var empty: some View {
        VStack(spacing: 22) {
            HStack(spacing: -34) {
                sample(.camp, .theme(.green), -9)
                sample(.wave, .theme(.blue), 0).scaleEffect(1.14).zIndex(1)
                sample(.dog, .theme(.red), 9)
            }
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("No photos in DeepSi album").font(.title2.weight(.bold))
                Text("Capture some depth photos to see them here").font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
        }
        .padding(24)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("GalleryEmptyState")
    }

    private func sample(_ scan: SampleScan, _ look: DepthLook, _ degrees: Double) -> some View {
        ScanPreview(scan: scan, look: look)
            .frame(width: 108, height: 144)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
            .rotationEffect(.degrees(degrees))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }

    private var noAccess: some View {
        ContentUnavailableView {
            Label("DeepSi can't see your captures", systemImage: "lock.rectangle.on.rectangle")
        } description: {
            Text("They are saved in the DeepSi album in Photos. Allow access to show them here.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.borderedProminent)
        }
        .accessibilityIdentifier("GalleryNoAccess")
    }

    // MARK: Loading

    @MainActor
    private func load() async {
        // Screenshot mode: the album is made up — PHPhotoLibrary is never
        // touched, so no permission prompt can cover the scene.
        if ScreenshotMode.isActive {
            #if DEBUG
            if UITestMode.isActive, UITestMode.gallery() == .empty { phase = .ready; return }
            #endif
            captures = (ScreenshotMode.scene == .album ? ScreenshotMode.simulatedAlbum() : ScreenshotMode.galleryItems()).map(Capture.init)
            phase = .ready
            return
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { phase = .noAccess; return }
        captures = Self.fetchAlbum()
        phase = .ready
    }

    private static func fetchAlbum() -> [Capture] {
        let named = PHFetchOptions()
        named.predicate = NSPredicate(format: "title = %@", albumName)
        guard let album = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: named).firstObject else { return [] }
        let newestFirst = PHFetchOptions()
        newestFirst.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var found: [Capture] = []
        PHAsset.fetchAssets(in: album, options: newestFirst).enumerateObjects { asset, _, _ in found.append(Capture(asset)) }
        return found
    }
}

/// Deleting goes through Photos, which asks the person itself and keeps the capture in Recently Deleted.
enum PhotoRemover {
    static func remove(_ asset: PHAsset) async -> Bool {
        await withCheckedContinuation { done in
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets([asset] as NSArray)
            } completionHandler: { removed, _ in
                done.resume(returning: removed)
            }
        }
    }
}

/// A grid tile. The clear base takes exactly the tile's space and the picture only covers it, so a tap always lands
/// on the tile under the finger and never on a neighbor's overflowing picture.
struct CaptureTile: View {
    let capture: Capture
    @State private var thumbnail: UIImage?

    private var picture: UIImage? {
        if case .mock(let item) = capture.source { return item.image }
        return thumbnail
    }

    var body: some View {
        Color(uiColor: .secondarySystemBackground)
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture).resizable().aspectRatio(contentMode: .fill)
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) { if capture.isVideo { videoBadge } }
            .contentShape(Rectangle())
            .accessibilityElement(children: .contain)
            .accessibilityLabel(capture.isVideo ? Text("Depth video") : Text("Depth photo"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("GalleryItem")
            .onAppear(perform: loadThumbnail)
    }

    private var videoBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "play.fill")
            if capture.duration > 0 { Text(verbatim: CaptureDays.clock(capture.duration)).monospacedDigit() }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Video"))
        .accessibilityIdentifier("VideoBadge")
    }

    private func loadThumbnail() {
        guard thumbnail == nil, let asset = capture.asset else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 450, height: 600), contentMode: .aspectFill, options: options) { result, _ in
            guard let result else { return }
            DispatchQueue.main.async { thumbnail = result }
        }
    }
}
