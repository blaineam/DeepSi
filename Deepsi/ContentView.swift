//
//  ContentView.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import Photos
import AVKit
import MillerKit

struct ContentView: View {
    enum SwipeHVDirection: String {
        case left, right, up, down, none 
    }

    func detectDirection(value: DragGesture.Value) -> SwipeHVDirection {
        Self.direction(from: value.startLocation, to: value.location)
    }

    /// Pure gesture classification (24 pt threshold, horizontal first).
    /// NB: the case names are historical — a finger moving RIGHT yields
    /// `.left` (→ previous color) and moving LEFT yields `.right` (→ next).
    static func direction(from start: CGPoint, to end: CGPoint) -> SwipeHVDirection {
          if start.x < end.x - 24 {
            return .left
          }
          if start.x > end.x + 24 {
            return .right
          }
          if start.y < end.y - 24 {
            return .down
          }
          if start.y > end.y + 24 {
            return .up
          }
        return .none
    }

    /// The color-cycling notification a classified swipe posts, if any.
    static func colorNotification(for direction: SwipeHVDirection) -> Notification.Name? {
        switch direction {
        case .left: return Notification.Name("DEEPSI.previousColor")
        case .right: return Notification.Name("DEEPSI.nextColor")
        default: return nil
        }
    }
    
    @State private var recording: Bool = false
    // Screenshot mode's gallery scene opens the gallery sheet at launch.
    @State private var showGallery: Bool = ScreenshotMode.scene == .gallery
    @State private var showAbout: Bool = false
    @State private var showPro: Bool = false

    /// Where the landscape control column (shutter, gallery, camera flip) goes. On a phone it follows the
    /// device like the stock Camera's controls do: trailing in `landscapeRight`, leading in `landscapeLeft`.
    /// On a tablet-sized canvas — the unfolded iPhone Duo's inner display (~669 pt tall), an iPad — the stock
    /// Camera keeps the shutter on the RIGHT whichever way it is held, and so does Deepsi: the primary
    /// controls sit under the right thumb, below the Duo's status column, never on the far left.
    static func controlsOnTrailingEdge(orientation: UIInterfaceOrientation?, canvas: CGSize) -> Bool {
        if min(canvas.width, canvas.height) >= 600 { return true }
        return orientation == .landscapeRight
    }

    private var currentOrientation: UIInterfaceOrientation? {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            return nil
        }
        return windowScene.effectiveGeometry.interfaceOrientation
    }

    @ViewBuilder
    var body: some View {
        ZStack() {
            DepthView().edgesIgnoringSafeArea(.all).gesture(DragGesture()
                .onEnded { value in
                #if DEBUG
                print("value ",value.translation.width)
                #endif
                  let direction = self.detectDirection(value: value)
                    if let name = Self.colorNotification(for: direction) {
                        NotificationCenter.default.post(name: name, object: nil)
                    }
                }
            )
            GeometryReader { geometry in
                if geometry.size.height > geometry.size.width {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button(action: {
                                showGallery = true
                            }) {
                                Image(systemName: "photo").resizable().padding(15)
                            }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                            .accessibilityIdentifier("GalleryButton")
                            Spacer()
                            shutterButton(stopIcon: "stop")
                            Spacer()
                            Button(action: {
                                  NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                            }) {
                                Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                            }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                            .accessibilityIdentifier("CameraToggleButton")
                            Spacer()
                        }
                    }
                } else {
                    HStack {
                        if Self.controlsOnTrailingEdge(orientation: currentOrientation, canvas: geometry.size) {
                            Spacer()
                            
                            VStack {
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("CameraToggleButton")
                                Spacer()
                                shutterButton(stopIcon: "stop.circle")
                                Spacer()
                                Button(action: {
                                    showGallery = true
                                }) {
                                    Image(systemName: "photo").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("GalleryButton")
                                Spacer()
                            }
                        }
                        if currentOrientation == UIInterfaceOrientation.landscapeLeft,
                           !Self.controlsOnTrailingEdge(orientation: currentOrientation, canvas: geometry.size) {
                            VStack {
                                Spacer()
                                Button(action: {
                                    showGallery = true
                                }) {
                                    Image(systemName: "photo.circle").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("GalleryButton")
                                Spacer()
                                shutterButton(stopIcon: "stop.circle")
                                Spacer()
                                Button(action: {
                                      NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.toggleCamera"), object: nil)
                                }) {
                                    Image(systemName: "arrow.triangle.2.circlepath.camera").resizable().padding(15)
                                }.frame(width: 50, height: 50).glassEffect(.regular, in: .circle)
                                .accessibilityIdentifier("CameraToggleButton")
                                Spacer()
                            }
                            Spacer()
                        }
                    }
                }
            }
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        showAbout = true
                    }) {
                        Image(systemName: "info").resizable().padding(12)
                    }.frame(width: 40, height: 40).glassEffect(.regular, in: .circle)
                    .accessibilityLabel(Text("About DeepSi"))
                    .accessibilityIdentifier("AboutButton")
                }
                Spacer()
            }.padding()
        }
        .tint(.accentColor)
        #if DEBUG
        .uiTestInstrumented()
        #endif
        .sheet(isPresented: $showGallery) {
            GalleryView(isPresented: $showGallery)
        }
        .sheet(isPresented: $showAbout) {
            AboutView(isPresented: $showAbout)
        }
        .sheet(isPresented: $showPro) {
            ProSheet(isPresented: $showPro)
        }
        .onReceive(NotificationCenter.default.publisher(for: ProAccess.showSheetNotification)) { _ in
            showPro = true
        }
        .onChange(of: showGallery) { _, open in if !open, !recording { PlansOffer.center.calmMoment() } }
        .onChange(of: recording) { _, now in if now { PlansOffer.center.startedSomething() } }
        .suiteOffer(PlansOffer.center) { ProSheet(isPresented: PlansOffer.center.presentation) }
    }
    /// How long the shutter is held before it counts as a hold rather than a tap.
    static let holdToRecordSeconds = 0.3

    enum ShutterAction: Equatable { case takePhoto, startRecording, stopRecording }

    /// A tap takes a photo, a hold starts recording, and either one stops a recording that is running.
    static func shutterAction(held: Bool, recording: Bool) -> ShutterAction {
        if recording { return .stopRecording }
        return held ? .startRecording : .takePhoto
    }

    /// The one shutter, for every layout. A press is a hold OR a tap, never both, and which one it was is read
    /// from the finger's own touch times (see `ShutterPressRecognizer`), so it can't depend on the device or on
    /// how busy the app is.
    private func shutterButton(stopIcon: String) -> some View {
        Button(action: {}) {
            Image(systemName: recording ? stopIcon : "record.circle").resizable().padding(15)
        }.frame(width: 70, height: 70).glassEffect(.regular, in: .circle)
            .accessibilityIdentifier("ShutterButton")
            #if DEBUG
            .uiTestValue(recording ? "recording" : "idle")
            #endif
            .gesture(ShutterPressGesture { shutterPressed(held: $0) })
    }

    private func shutterPressed(held: Bool) {
        switch Self.shutterAction(held: held, recording: recording) {
        case .takePhoto:
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.capturePicture"), object: nil)
        case .startRecording:
            guard ProStore.shared.isPro else { showPro = true; return }
            recording = true
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.startRecording"), object: nil)
        case .stopRecording:
            recording = false
            NotificationCenter.default.post(name: NSNotification.Name("DEEPSI.stopRecording"), object: nil)
        }
    }
}

/// The shutter press as a SwiftUI gesture: calls `onPress` once per press, `true` for a hold (while the finger is
/// still down) and `false` for a tap.
struct ShutterPressGesture: UIGestureRecognizerRepresentable {
    let onPress: (_ held: Bool) -> Void

    func makeUIGestureRecognizer(context: Context) -> ShutterPressRecognizer {
        let recognizer = ShutterPressRecognizer(target: nil, action: nil)
        recognizer.onPress = onPress
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: ShutterPressRecognizer, context: Context) {
        recognizer.onPress = onPress
    }

    // The recognizer reports through `onPress`.
    func handleUIGestureRecognizerAction(_ recognizer: ShutterPressRecognizer, context: Context) {}
}

/// Tells a tap from a hold by when the finger went down and came up, not by when the app got round to it.
///
/// A timer alone gets this wrong when the main thread is busy, as it is right after a photo: the finger is already
/// up, but the timer fires before the app has seen the release, and a quick tap starts a recording. So a hold
/// starts only after one more short wait that ends on time, which lets any pending release arrive first, and a
/// release is always judged by its touch times.
final class ShutterPressRecognizer: UIGestureRecognizer {
    /// The short wait before a hold starts, for a release that has not been delivered yet.
    static let settleSeconds = 0.02
    /// A wait that ends this late means the main thread was busy, so a release may still be pending.
    static let lateness = 0.05
    /// A press that slides further than this before it counts as a hold is neither a tap nor a hold.
    static let maximumSlide = 44.0

    var onPress: ((_ held: Bool) -> Void)?

    private weak var finger: UITouch?
    private var downAt: TimeInterval = 0
    private var downPoint: CGPoint = .zero
    private var settleDueAt: TimeInterval = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    nonisolated static func isHold(downAt: TimeInterval, upAt: TimeInterval) -> Bool {
        upAt - downAt >= ContentView.holdToRecordSeconds
    }

    nonisolated static func ranLate(dueAt: TimeInterval, now: TimeInterval) -> Bool {
        now - dueAt > lateness
    }

    // The shutter's Button only draws the press; neither recognizer may cancel the other.
    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else {
            touches.forEach { ignore($0, for: event) }
            return
        }
        finger = touch
        downAt = touch.timestamp
        downPoint = touch.location(in: nil)
        perform(#selector(settle), with: nil, afterDelay: ContentView.holdToRecordSeconds, inModes: [.common])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible, let finger, touches.contains(finger) else { return }
        let point = finger.location(in: nil)
        if hypot(point.x - downPoint.x, point.y - downPoint.y) > Self.maximumSlide { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        if state == .possible {
            onPress?(Self.isHold(downAt: downAt, upAt: finger.timestamp))
        }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        state = state == .possible ? .failed : .cancelled
    }

    override func reset() {
        super.reset()
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        finger = nil
    }

    /// Still down after the hold time, as far as the app knows: wait a moment for a release that is on its way.
    @objc private func settle() {
        settleDueAt = ProcessInfo.processInfo.systemUptime + Self.settleSeconds
        perform(#selector(startHold), with: nil, afterDelay: Self.settleSeconds, inModes: [.common])
    }

    @objc private func startHold() {
        guard finger != nil, state == .possible else { return }
        if Self.ranLate(dueAt: settleDueAt, now: ProcessInfo.processInfo.systemUptime) { return settle() }
        state = .began
        onPress?(true)
    }
}

/// About/Support sheet: the app's only settings-adjacent surface, so the
/// MillerKit support + rating sections live here.
struct AboutView: View {
    @Binding var isPresented: Bool
    @State private var showPro = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    // Pro any time, not only behind a locked theme.
                    Button { showPro = true } label: { Label("DeepSi Pro", systemImage: "sparkles") }
                        .accessibilityIdentifier("AboutPro")
                }
                SupportSection(app: .deepSi)
                LoveThisAppSection(app: .deepSi)
                // A sheet titled "About DeepSi" that never showed a version or
                // a privacy policy. AboutSection supplies both.
                AboutSection(app: .deepSi)
            }
            .accessibilityIdentifier("AboutForm")
            .navigationTitle(Text("About DeepSi"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                isPresented = false
            }) {
                Text("Done")
            }
            .accessibilityIdentifier("AboutDoneButton"))
        }
        .sheet(isPresented: $showPro) { ProSheet(isPresented: $showPro) }
        #if DEBUG
        .uiTestInstrumented()
        #endif
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

struct GalleryView: View {
    @State private var assets: [PHAsset] = []
    @State private var selectedAsset: PHAsset?
    @State private var isLoading = true
    // Screenshot mode's mock "DeepSi album" (no PHPhotoLibrary access).
    @State private var mockItems: [ScreenshotMode.GalleryItem] = []
    #if DEBUG
    /// UI-test mode: the mock tile whose detail is open.
    @State private var mockDetail: UITestDetailItem?
    #endif
    @Binding var isPresented: Bool

    private let imageManager = PHImageManager.default()
    private let albumName = "DeepSi"

    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView("Loading photos...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("GalleryLoading")
                } else if !mockItems.isEmpty {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                            ForEach(mockItems) { item in
                                MockGalleryItemView(item: item)
                                #if DEBUG
                                    .onTapGesture {
                                        // Screenshot mode alone keeps the tiles inert.
                                        guard UITestMode.isActive,
                                              let media = UITestMode.detailMedia(for: item) else { return }
                                        mockDetail = UITestDetailItem(media: media)
                                    }
                                #endif
                            }
                        }
                        .padding()
                    }
                    .accessibilityIdentifier("GalleryGrid")
                } else if assets.isEmpty {
                    VStack {
                        Image(systemName: "photo")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        Text("No photos in DeepSi album")
                            .font(.title2)
                            .foregroundColor(.gray)
                        Text("Capture some depth photos to see them here")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("GalleryEmptyState")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                            ForEach(assets, id: \.localIdentifier) { asset in
                                GalleryItemView(asset: asset) {
                                    selectedAsset = asset
                                }
                            }
                        }
                        .padding()
                    }
                    .accessibilityIdentifier("GalleryGrid")
                }
            }
            .navigationTitle("DeepSi Gallery")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") {
                isPresented = false
            }
            .accessibilityIdentifier("GalleryDoneButton"))
        }
        .sheet(item: Binding<IdentifiableAsset?>(
            get: { selectedAsset.map(IdentifiableAsset.init) },
            set: { _ in selectedAsset = nil }
        )) { identifiableAsset in
            AssetDetailView(asset: identifiableAsset.asset)
        }
        #if DEBUG
        .sheet(item: $mockDetail) { detail in
            AssetDetailView(media: detail.media)
        }
        #endif
        .onAppear {
            loadPhotos()
        }
    }
    
    private func loadPhotos() {
        // Screenshot mode: mock the album fetch entirely — PHPhotoLibrary is
        // never touched, so no permission prompt can cover the scene.
        if ScreenshotMode.isActive {
            #if DEBUG
            if UITestMode.isActive, UITestMode.gallery() == .empty {
                // An empty (or denied / missing) album: the empty state.
                self.mockItems = []
                self.isLoading = false
                return
            }
            #endif
            self.mockItems = ScreenshotMode.galleryItems()
            self.isLoading = false
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized else {
                DispatchQueue.main.async {
                    self.isLoading = false
                }
                return
            }
            
            let options = PHFetchOptions()
            options.predicate = NSPredicate(format: "title = %@", albumName)
            let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options)
            
            guard let album = albums.firstObject else {
                DispatchQueue.main.async {
                    self.isLoading = false
                }
                return
            }
            
            let assetOptions = PHFetchOptions()
            assetOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let fetchResult = PHAsset.fetchAssets(in: album, options: assetOptions)
            
            var loadedAssets: [PHAsset] = []
            fetchResult.enumerateObjects { asset, _, _ in
                loadedAssets.append(asset)
            }
            
            DispatchQueue.main.async {
                self.assets = loadedAssets
                self.isLoading = false
            }
        }
    }
}

/// Screenshot-mode twin of GalleryItemView: identical chrome (tile size,
/// corner radius, video play badge) over an in-memory image instead of a
/// PHAsset.
struct MockGalleryItemView: View {
    let item: ScreenshotMode.GalleryItem

    var body: some View {
        Image(uiImage: item.image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 120, height: 120)
            .clipped()
            .cornerRadius(8)
            .overlay(
                item.isVideo ?
                VStack {
                    Spacer()
                    HStack {
                        Image(systemName: "play.circle.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                            .accessibilityIdentifier("VideoBadge")
                        Spacer()
                    }
                    .padding(8)
                } : nil
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("GalleryItem")
    }
}

struct GalleryItemView: View {
    let asset: PHAsset
    let onTap: () -> Void
    @State private var image: UIImage?
    
    private let imageManager = PHImageManager.default()
    
    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 120, height: 120)
                    .clipped()
                    .cornerRadius(8)
                    .overlay(
                        asset.mediaType == .video ? 
                        VStack {
                            Spacer()
                            HStack {
                                Image(systemName: "play.circle.fill")
                                    .foregroundColor(.white)
                                    .font(.title2)
                                    .accessibilityIdentifier("VideoBadge")
                                Spacer()
                            }
                            .padding(8)
                        } : nil
                    )
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 120, height: 120)
                    .overlay(
                        ProgressView()
                    )
            }
        }
        .onTapGesture {
            onTap()
        }
        .onAppear {
            loadImage()
        }
    }
    
    private func loadImage() {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true
        
        imageManager.requestImage(for: asset, targetSize: CGSize(width: 200, height: 200), contentMode: .aspectFit, options: options) { result, _ in
            DispatchQueue.main.async {
                self.image = result
            }
        }
    }
}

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

struct AssetDetailView: View {
    let media: DetailMedia
    @State private var image: UIImage?
    @State private var videoURL: URL?
    @State private var isLoadingVideo = false
    @State private var shareItems: [Any] = []
    @State private var showShareSheet = false
    @State private var isPreparingShare = false
    
    private let imageManager = PHImageManager.default()

    init(asset: PHAsset) {
        self.media = .asset(asset)
    }

    init(media: DetailMedia) {
        self.media = media
    }

    private var mediaType: PHAssetMediaType { media.mediaType }
    
    var body: some View {
        NavigationView {
            VStack {
                if mediaType == .image {
                    if let image = image {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .accessibilityIdentifier("AssetDetailImage")
                    } else {
                        ProgressView("Loading image...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if mediaType == .video {
                    if let videoURL = videoURL {
                        VideoPlayerView(url: videoURL)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ProgressView("Loading video...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                shareAsset()
            }) {
                if isPreparingShare {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title2)
                }
            }
            .accessibilityIdentifier("AssetDetailShareButton")
            .disabled(!isMediaReadyForSharing() || isPreparingShare))
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(activityItems: shareItems)
        }
        .onAppear {
            switch media {
            case .asset(let asset):
                if asset.mediaType == .image {
                    loadFullImage(asset)
                } else if asset.mediaType == .video {
                    loadVideo(asset)
                }
            case .image(let loaded):
                image = loaded
            case .video(let url):
                videoURL = url
            }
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
        controller.view.accessibilityIdentifier = "AssetDetailVideoPlayer"
        return controller
    }
    
    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}
}

struct IdentifiableAsset: Identifiable {
    let id = UUID()
    let asset: PHAsset
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
