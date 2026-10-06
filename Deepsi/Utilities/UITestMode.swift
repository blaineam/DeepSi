//
//  UITestMode.swift
//  Deepsi
//
//  DEBUG-ONLY hermetic mode for the XCUITest suite, layered on top of the
//  screenshot rig (ScreenshotMode.swift, which stays exactly as it is):
//
//      -DeepsiScreenshotMode 1 -DeepsiScreenshotScene <scene>
//      -DeepsiScreenshotFixtures <docs/screenshot-fixtures>
//      -DeepsiUITestMode 1
//      -DeepsiUITestGallery <populated|empty>      (default populated)
//
//  When active:
//    • saves go to an in-memory PhotoLibraryClient (no Photos TCC prompt,
//      nothing written into the simulator's library) and are counted on an
//      accessibility-only "CapturedCount" probe;
//    • the microphone is never touched (SilentAudioRecorder);
//    • a recording that received no sensor frames (there is no sensor in the
//      simulator) is fed deterministic synthetic frames of the current still,
//      so the REAL VideoWriter path runs end to end;
//    • settings persist to a volatile UserDefaults suite wiped at launch, so
//      theme swipes never leak between runs or into the install's defaults;
//    • the rating prompt never counts or asks;
//    • animations are off;
//    • About rows' openURL calls are captured ("LastOpenedURL") instead of
//      leaving the app;
//    • the mock gallery tiles open the real AssetDetailView over in-memory
//      media (the fixture still / the fixture video), and the gallery can be
//      launched empty.
//
//  The whole file compiles out of Release builds: every call site is wrapped
//  in #if DEBUG, so production behaviour is untouched.
//

#if DEBUG
import SwiftUI
import Photos
import CoreMedia

enum UITestMode {
    static let modeFlag = "-DeepsiUITestMode"
    static let galleryFlag = "-DeepsiUITestGallery"
    static let defaultsSuiteName = "DeepsiUITests"

    enum GalleryFixture: String {
        case populated, empty
    }

    static var isActive: Bool { isActive(in: ProcessInfo.processInfo.arguments) }

    static func isActive(in arguments: [String]) -> Bool {
        ScreenshotMode.value(for: modeFlag, in: arguments) == "1"
    }

    static func gallery(in arguments: [String] = ProcessInfo.processInfo.arguments) -> GalleryFixture {
        ScreenshotMode.value(for: galleryFlag, in: arguments).flatMap(GalleryFixture.init(rawValue:)) ?? .populated
    }

    /// Called once from DeepsiApp.init, before any view (and so before the
    /// depth controller reads the persisted theme) exists.
    static func prepareForLaunch() {
        guard isActive else { return }
        UIView.setAnimationsEnabled(false)
        if let defaults = UserDefaults(suiteName: defaultsSuiteName) {
            defaults.removePersistentDomain(forName: defaultsSuiteName)
            DeepsiSettings.defaults = defaults
        }
    }

    // MARK: - Recording

    /// Deterministic stand-in for sensor frames: `count` copies of `still`
    /// on an exact 30 fps presentation grid.
    static func syntheticFrames(from still: UIImage, count: Int = 15, fps: Int = 30) -> [[String: Any]] {
        (0..<count).map { index in
            [
                "image": still,
                "time": CMTime(value: CMTimeValue(index * 600 / fps), timescale: 600),
            ]
        }
    }

    // MARK: - Gallery fixtures

    /// The fixture depth video (DEEPSI-Video-*.mp4) backing the mock album's
    /// video tile.
    static func fixtureVideoURL(in arguments: [String] = ProcessInfo.processInfo.arguments) -> URL? {
        guard let directory = ScreenshotMode.fixturesDirectory(in: arguments),
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return nil }
        return names.sorted()
            .first { $0.hasPrefix("DEEPSI-Video-") && $0.hasSuffix(".mp4") }
            .map { directory.appendingPathComponent($0) }
    }

    /// The detail media a mock tile opens.
    static func detailMedia(for item: ScreenshotMode.GalleryItem) -> DetailMedia? {
        if item.isVideo {
            return fixtureVideoURL().map(DetailMedia.video)
        }
        return .image(item.image)
    }
}

/// What the UI tests can observe about side effects that otherwise leave no
/// visible trace (a save into Photos, an openURL hand-off).
final class UITestProbe: ObservableObject {
    static let shared = UITestProbe()

    @Published private(set) var savedCount = 0
    @Published private(set) var lastOpenedURL = ""

    func recordSave() {
        DispatchQueue.main.async { self.savedCount += 1 }
    }

    func recordOpen(_ url: URL) {
        lastOpenedURL = url.absoluteString
    }
}

/// Accessibility-only elements exposing UITestProbe. 1×1 and clear: no
/// visible change, nothing hit-testable.
struct UITestProbeView: View {
    @ObservedObject private var probe = UITestProbe.shared

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: "CapturedCount"))
                .accessibilityValue(Text(verbatim: "\(probe.savedCount)"))
                .accessibilityIdentifier("CapturedCount")
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: "LastOpenedURL"))
                .accessibilityValue(Text(verbatim: probe.lastOpenedURL))
                .accessibilityIdentifier("LastOpenedURL")
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// UI-test mode: a stable accessibility value for state the view only
    /// shows as an icon (the shutter's idle/recording). Untouched otherwise.
    @ViewBuilder
    func uiTestValue(_ value: String) -> some View {
        if UITestMode.isActive {
            self.accessibilityValue(Text(verbatim: value))
        } else {
            self
        }
    }

    /// UI-test mode: expose the probe and capture openURL hand-offs.
    @ViewBuilder
    func uiTestInstrumented() -> some View {
        if UITestMode.isActive {
            self
                .overlay(alignment: .topLeading) { UITestProbeView() }
                .environment(\.openURL, OpenURLAction { url in
                    UITestProbe.shared.recordOpen(url)
                    return .handled
                })
        } else {
            self
        }
    }
}

/// PhotoLibraryClient that never touches PhotoKit: always authorized, keeps
/// one fake "DeepSi" album, and counts what is saved.
final class InMemoryPhotoLibrary: PhotoLibraryClient {
    static let shared = InMemoryPhotoLibrary()

    private let lock = NSLock()
    private var albumNames: Set<String> = []
    private(set) var savedImages: [UIImage] = []
    private(set) var savedVideos: [URL] = []

    func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void) {
        handler(.authorized)
    }

    func fetchAlbum(named name: String) -> PHAssetCollection? {
        // A PHAssetCollection can't be minted without PhotoKit; PhotoManager
        // treats nil as "not yet created" and creates it before every add,
        // which this client records as a no-op.
        nil
    }

    func createAlbum(named name: String, completion: @escaping (Bool, Error?) -> Void) {
        lock.lock(); albumNames.insert(name); lock.unlock()
        completion(true, nil)
    }

    func addImage(_ image: UIImage, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        lock.lock(); savedImages.append(image); lock.unlock()
        UITestProbe.shared.recordSave()
        completion(true, nil)
    }

    func addVideo(at url: URL, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        let ok = FileManager.default.fileExists(atPath: url.path)
        if ok {
            lock.lock(); savedVideos.append(url); lock.unlock()
            UITestProbe.shared.recordSave()
        }
        completion(ok, nil)
    }
}

/// AudioRecorder that never opens the AVAudioSession or asks for the
/// microphone: start is a no-op and stop reports "no audio".
final class SilentAudioRecorder: AudioRecorder {
    override func start() {}

    override func stop(completion: @escaping (URL?) -> Void) {
        completion(nil)
    }
}

/// A sheet item for a mock tile's detail.
struct UITestDetailItem: Identifiable {
    let id = UUID()
    let media: DetailMedia
}
#endif
