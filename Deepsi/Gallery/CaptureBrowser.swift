//
//  CaptureBrowser.swift
//  Deepsi
//
//  One capture, full size, with its neighbors a swipe away.
//

import SwiftUI
import Photos
import AVKit

/// What AssetDetailView shows. Production always passes a Photos asset; the
/// in-memory cases let the DEBUG UI-test mode drive the same screen from the
/// fixture captures (no PHAsset can be minted without the Photos library).
enum DetailMedia {
    case asset(PHAsset)
    case image(UIImage)
    case video(URL)

    var mediaType: PHAssetMediaType {
        switch self {
        case .asset(let asset): return asset.mediaType
        case .image: return .image
        case .video: return .video
        }
    }
}

struct CaptureBrowser: View {
    let captures: [Capture]
    let onDelete: (Capture) -> Void
    @State private var current: String?
    @State private var removed: Set<String> = []
    @Environment(\.dismiss) private var dismiss

    init(captures: [Capture], current: String, onDelete: @escaping (Capture) -> Void) {
        self.captures = captures
        self.onDelete = onDelete
        _current = State(initialValue: current)
    }

    private var pages: [Capture] { captures.filter { !removed.contains($0.id) } }
    private var shown: Capture? { pages.first { $0.id == current } }

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pages) { capture in
                        if let media = capture.media {
                            AssetDetailView(media: media, isCurrent: capture.id == current)
                                .containerRelativeFrame([.horizontal, .vertical])
                                .id(capture.id)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .background(Color.black)
            .toolbarTitleDisplayMode(.inline)
            .toolbar { bar }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    @ToolbarContentBuilder
    private var bar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if let date = shown?.date {
                VStack(spacing: 0) {
                    Text(date, format: .dateTime.month().day().year()).font(.subheadline.weight(.semibold))
                    Text(date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if let shown, let asset = shown.asset {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .destructive) { Task { await delete(shown, asset) } } label: { Image(systemName: "trash") }
                    .accessibilityLabel(Text("Delete"))
                    .accessibilityIdentifier("AssetDetailDeleteButton")
            }
        }
    }

    private func delete(_ capture: Capture, _ asset: PHAsset) async {
        guard await PhotoRemover.remove(asset) else { return }
        let index = pages.firstIndex(of: capture) ?? 0
        removed.insert(capture.id)
        onDelete(capture)
        guard !pages.isEmpty else { return dismiss() }
        current = pages[min(index, pages.count - 1)].id
    }
}

struct AssetDetailView: View {
    let media: DetailMedia
    /// Off-screen neighbors are loaded early for a smooth swipe, but keep quiet: no Share button, no player.
    var isCurrent = true
    @State private var image: UIImage?
    @State private var videoURL: URL?
    @State private var isLoadingVideo = false
    @State private var shareItems: [Any] = []
    @State private var showShareSheet = false
    @State private var isPreparingShare = false

    private let imageManager = PHImageManager.default()
    private var mediaType: PHAssetMediaType { media.mediaType }

    var body: some View {
        ZStack {
            Color.black
            if mediaType == .image {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, 8)
                        .accessibilityLabel(Text("Depth photo"))
                        .accessibilityIdentifier(isCurrent ? "AssetDetailImage" : "AssetDetailNeighbor")
                } else {
                    ProgressView("Loading image...")
                }
            } else if mediaType == .video {
                if let videoURL, isCurrent {
                    VideoPlayerView(url: videoURL)
                } else {
                    ProgressView("Loading video...")
                }
            }
        }
        .accessibilityHidden(!isCurrent)
        .toolbar {
            if isCurrent {
                ToolbarItem(placement: .topBarTrailing) { shareButton }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(activityItems: shareItems)
        }
        .onAppear(perform: load)
    }

    private var shareButton: some View {
        Button(action: shareAsset) {
            if isPreparingShare {
                ProgressView()
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .accessibilityLabel(Text("Share"))
        .accessibilityIdentifier("AssetDetailShareButton")
        .disabled(!isMediaReadyForSharing() || isPreparingShare)
    }

    private func load() {
        switch media {
        case .asset(let asset):
            if asset.mediaType == .image, image == nil {
                loadFullImage(asset)
            } else if asset.mediaType == .video, videoURL == nil {
                loadVideo(asset)
            }
        case .image(let loaded):
            image = loaded
        case .video(let url):
            videoURL = url
        }
    }

    private func loadFullImage(_ asset: PHAsset) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        
        imageManager.requestImage(for: asset, targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit, options: options) { result, _ in
            DispatchQueue.main.async {
                self.image = result
            }
        }
    }
    
    private func loadVideo(_ asset: PHAsset) {
        isLoadingVideo = true
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        
        imageManager.requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
            if let urlAsset = avAsset as? AVURLAsset {
                DispatchQueue.main.async {
                    self.videoURL = urlAsset.url
                    self.isLoadingVideo = false
                }
            } else {
                DispatchQueue.main.async {
                    self.isLoadingVideo = false
                }
            }
        }
    }
    
    private func isMediaReadyForSharing() -> Bool {
        Self.isMediaReadyForSharing(mediaType: mediaType,
                                    imageLoaded: image != nil,
                                    videoURL: videoURL,
                                    isLoadingVideo: isLoadingVideo)
    }

    /// Share-button readiness. Images need their full-size image loaded.
    /// Videos are ready once loaded OR whenever no load is in flight: a
    /// video without a URL is (re)requested lazily by shareAsset(), so a
    /// failed initial load still leaves the button usable as a retry.
    static func isMediaReadyForSharing(mediaType: PHAssetMediaType, imageLoaded: Bool,
                                       videoURL: URL?, isLoadingVideo: Bool) -> Bool {
        if mediaType == .image {
            return imageLoaded
        } else if mediaType == .video {
            return videoURL != nil || (!isLoadingVideo && videoURL == nil)
        }
        return false
    }
    
    private func shareAsset() {
        guard isMediaReadyForSharing() else {
            #if DEBUG
            print("Media not ready for sharing")
            #endif
            return
        }
        
        isPreparingShare = true
        
        if mediaType == .image {
            guard let loadedImage = image else {
                #if DEBUG
                print("Image not loaded")
                #endif
                isPreparingShare = false
                return
            }
            #if DEBUG
            print("Sharing image")
            #endif
            shareItems = [loadedImage]
            isPreparingShare = false
            showShareSheet = true
        } else if mediaType == .video {
            if let loadedVideoURL = videoURL {
                #if DEBUG
                print("Sharing video URL")
                #endif
                shareItems = [loadedVideoURL]
                isPreparingShare = false
                showShareSheet = true
            } else {
                // For videos that haven't been loaded yet, load and share
                // (only a Photos asset can be missing its URL here).
                guard case .asset(let asset) = media else {
                    isPreparingShare = false
                    return
                }
                #if DEBUG
                print("Loading video for sharing")
                #endif
                let options = PHVideoRequestOptions()
                options.isNetworkAccessAllowed = true
                
                imageManager.requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                    DispatchQueue.main.async {
                        if let urlAsset = avAsset as? AVURLAsset {
                            self.videoURL = urlAsset.url
                            self.shareItems = [urlAsset.url]
                            self.isPreparingShare = false
                            self.showShareSheet = true
                        } else {
                            self.isPreparingShare = false
                        }
                    }
                }
            }
        }
    }
}

struct VideoPlayerView: UIViewControllerRepresentable {
    let url: URL
    
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = AVPlayer(url: url)
        controller.view.backgroundColor = .black
        controller.view.accessibilityIdentifier = "AssetDetailVideoPlayer"
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
