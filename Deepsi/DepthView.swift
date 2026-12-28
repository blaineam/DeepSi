import Foundation
import AVFoundation
import SwiftUI

struct DepthView: UIViewControllerRepresentable {
   typealias UIViewControllerType = DepthMapViewController
   
   func makeUIViewController(context: Context) -> DepthMapViewController {
      return DepthMapViewController()
   }
   func updateUIViewController(_ uiViewController:
                               DepthView.UIViewControllerType, context:
   UIViewControllerRepresentableContext<DepthView>) { }
}


class DepthMapViewController: UIViewController, AVCaptureDepthDataOutputDelegate {
    
    var captureSession: AVCaptureSession?
    var depthOutput: AVCaptureDepthDataOutput?
    var audioRecorder: AudioRecorder = DepthMapViewController.makeAudioRecorder()
    var imageView: UIImageView = UIImageView()
    /// Confined to `dataOutputQueue` (with `recording`/`frameClock`): the
    /// depth callback appends frames there, start/stopRecording hop onto it.
    var frames: [[String:Any]] = []
    var recording: Bool = false
    var frameClock: DepthFrameClock = DepthFrameClock()
    /// Delegate + per-frame work queue. userInteractive QoS: each frame's
    /// colorize must finish within one frame interval (~33 ms at the 30 fps
    /// depth hardware maximum) or frames back up.
    let dataOutputQueue = DispatchQueue(label: "deepsi.depth-data", qos: .userInteractive, autoreleaseFrequency: .workItem)
    /// UIKit state mirrored for the capture queue — UIKit must only be read
    /// on the main thread, so the depth callback reads these copies instead
    /// (refreshed on every layout pass).
    var capturedOrientation: UIInterfaceOrientation = .portrait
    var capturedViewPort: CGRect = .zero
    var rearCamera: Bool = true
    var videoWriter: VideoWriter = VideoWriter()
    var colors: [UIColor] = [
        .red,
        .orange,
        .yellow,
        .green,
        .systemMint,
        .cyan,
        .blue,
        .purple,
        .systemFill,
        .brown,
        .gray,
        .darkGray
    ]
    /// What the depth is colored with. Change it on the main thread; the capture queue reads the two copies below.
    var look: DepthLook = LookSession.shared.saved {
        didSet { self.applyLook() }
    }
    /// The look's single color, for the 12 themes and custom tints.
    private(set) var lookColor: UIColor = .blue
    /// The look's own color table (Heat Vision, Dual Tone), or nil for a single color over the background.
    private(set) var lookTable: CIImage?

    /// The theme's color. Setting one of the 12 colors switches to that theme.
    var color: UIColor {
        get { self.look.singleColor }
        set { if let theme = DepthColorTheme.matching(newValue) { self.look = .theme(theme) } }
    }

    private func applyLook() {
        self.lookColor = self.look.singleColor
        self.lookTable = self.look.fixedRamp.flatMap(ScanPainter.lookupTable)
        self.exposeThemeForUITests()
    }
    /// Lazy: PhotoManager's init fetches the DeepSi album, which triggers the
    /// Photos permission prompt — defer that to the first save (capture /
    /// stop-recording) instead of app launch. Screenshot mode never saves,
    /// so its scenes stay free of TCC dialogs.
    lazy var photoManager: PhotoManager = DepthMapViewController.makePhotoManager()

    static func makePhotoManager() -> PhotoManager {
        #if DEBUG
        if UITestMode.isActive {
            return PhotoManager(albumName: "DeepSi", library: InMemoryPhotoLibrary.shared)
        }
        #endif
        return PhotoManager(albumName: "DeepSi")
    }

    static func makeAudioRecorder() -> AudioRecorder {
        #if DEBUG
        if UITestMode.isActive { return SilentAudioRecorder() }
        #endif
        return AudioRecorder()
    }

    /// A capture landed in the library: count it toward the rating prompt and the Pro offer.
    private func noteSuccessfulCapture() {
        #if DEBUG
        if UITestMode.isActive { return }
        #endif
        Task { @MainActor in PlansOffer.captured() }
    }
    
    var orientation: UIInterfaceOrientation {
        guard let orientation = self.view.window?.windowScene?.effectiveGeometry.interfaceOrientation else {
            return .portrait
        }
        return orientation
    }
    override func viewWillAppear(_ animated: Bool) {
        self.imageView.frame = self.viewIfLoaded?.frame ?? .zero
        self.view.addSubview(self.imageView)
        self.refreshCaptureGeometry()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        self.refreshCaptureGeometry()
    }

    /// Mirrors main-thread-only UIKit geometry into plain values the depth
    /// callback can read from its capture queue.
    func refreshCaptureGeometry() {
        self.capturedOrientation = self.orientation
        self.capturedViewPort = self.viewIfLoaded?.frame ?? .zero
        self.renderScreenshotSceneIfNeeded()
    }

    /// Screenshot mode: render the fixture still through the real colorize
    /// path (decolorize → re-colorize per scene theme) instead of streaming
    /// the sensor. Re-runs on layout so the crop always matches the final
    /// geometry; cheap (a couple of CIFilter passes on a small still).
    func renderScreenshotSceneIfNeeded() {
        guard let scene = ScreenshotMode.scene else { return }
        let scale = self.traitCollection.displayScale
        let pixelPort = CGRect(x: 0, y: 0,
                               width: self.capturedViewPort.width * scale,
                               height: self.capturedViewPort.height * scale)
        guard let image = ScreenshotMode.liveImage(scene: scene, viewPort: pixelPort, look: self.look) else { return }
        self.imageView.image = image
    }

   override func viewDidLoad() {
      super.viewDidLoad()
       self.applyLook()
       startCapture()
       
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.toggleCamera),
           name: Notification.Name("DEEPSI.toggleCamera"),
           object: nil)
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.startRecording),
           name: Notification.Name("DEEPSI.startRecording"),
           object: nil)
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.stopRecording),
           name: Notification.Name("DEEPSI.stopRecording"),
           object: nil)
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.capturePicture),
           name: Notification.Name("DEEPSI.capturePicture"),
           object: nil)
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.nextColor),
           name: Notification.Name("DEEPSI.nextColor"),
           object: nil)
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.previousColor),
           name: Notification.Name("DEEPSI.previousColor"),
           object: nil)
       // Recolor live when the theme is changed via the Set Setting intent.
       NotificationCenter.default.addObserver(
           self,
           selector: #selector(self.colorThemeChanged),
           name: DeepsiSettings.colorThemeChangedNotification,
           object: nil)
   }

    /// Screenshot (UI-test) mode only: expose the live theme on the depth
    /// view so XCUITests can assert swipe cycling. Normal launches never
    /// change the view's accessibility.
    func exposeThemeForUITests() {
        guard ScreenshotMode.isActive else { return }
        self.imageView.isAccessibilityElement = true
        self.imageView.accessibilityIdentifier = "DepthImage"
        if case .theme(let theme) = self.look {
            self.imageView.accessibilityValue = theme.rawValue
        } else {
            self.imageView.accessibilityValue = self.look.id
        }
    }

    /// The look was changed in the picker, by Shortcuts, or by a purchase or refund. A screenshot scene keeps its own
    /// look until someone picks another (LookSession).
    @objc func colorThemeChanged() {
        let now = LookSession.shared.current
        guard now != self.look else { return }
        self.look = now
        self.renderScreenshotSceneIfNeeded()
    }
    
    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime, connection: AVCaptureConnection) {
        // Runs on dataOutputQueue: ALL per-frame work stays off the main
        // thread. The previous implementation hopped to the main queue and
        // colorized there (creating a fresh CIContext every frame), which
        // capped throughput at ~22-24 fps while the output discarded the
        // late backlog. Only the final UIImageView assignment touches main.
        guard let image = depthData.depthMapTransformedImage(orientation: self.capturedOrientation, viewPort: self.capturedViewPort, colorTheme: self.lookColor, table: self.lookTable, rearCamera: self.rearCamera) else { return }
        self.handleColorizedFrame(image, deliveredSeconds: timestamp.seconds)
    }

    /// Per-frame bookkeeping after colorize, on `dataOutputQueue`: appends
    /// the frame to the recording (when one is running) and shows it.
    /// Split out of the delegate callback so the recording state machine is
    /// testable without camera hardware.
    func handleColorizedFrame(_ image: UIImage, deliveredSeconds: Double) {
        if self.recording, let presentationTime = self.frameClock.presentationTime(forDeliveredSeconds: deliveredSeconds) {
            // Real delivery PTS (not an assumed 1/60 grid) — playback speed
            // is correct at whatever rate the sensor actually achieved.
            self.frames.append([
                "image": image,
                "time": presentationTime
                ])
        }
        DispatchQueue.main.async {
            self.imageView.image = image
        }
    }
    
    func startCapture() {
        // Screenshot mode never touches AVCaptureSession (no camera, no
        // "Incompatible Device" alert in the simulator); the fixture still
        // is rendered in renderScreenshotSceneIfNeeded() instead.
        guard !ScreenshotMode.isActive else { return }
        if let capturing = captureSession, capturing.isRunning {
            captureSession?.stopRunning()
        }
        
        self.captureSession = AVCaptureSession()
        // .inputPriority: the device's activeFormat/activeDepthDataFormat
        // (selected below via DepthFormatPicker) decide resolution and rate.
        // The previous .photo preset pinned a photo-oriented format whose
        // depth delivery tops out below the 30 fps hardware ceiling.
        self.captureSession?.sessionPreset = .inputPriority
        self.depthOutput = AVCaptureDepthDataOutput()
        // Keep every frame: per-frame work now runs entirely on the
        // userInteractive callback queue and keeps up with the 30 fps
        // maximum depth rate, so late-frame discarding would only lose
        // recording frames.
        self.depthOutput?.alwaysDiscardsLateDepthData = false
        self.depthOutput?.setDelegate(self, callbackQueue: self.dataOutputQueue)
        var device = AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .depthData, position: .back)
        if device == nil {
            device = AVCaptureDevice.default(.builtInDualCamera, for: .depthData, position: .back)
            if device != nil {
                let alert = UIAlertController(title: String(localized: "Poor Depth Capture Quality"), message: String(localized: "Your device does not have the necessary technology for True Depth, so it cannot operate in complete darkness because it relies on comparing the data read from 2 regular rear cameras. This is still supported but with greatly reduced quality."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default, handler: { (_) in
                     }))
                self.present(alert, animated: true, completion: nil)
            }
        }
        
        if !self.rearCamera {
            device = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .depthData, position: .front)
        }
        
        guard device != nil else {
            let lastAlert = UIAlertController(title: String(localized: "Incompatible Device"), message: String(localized: "Your device does not appear to have the hardware needed to capture depth videos and photos. Your device needs to have either dual rear cameras, Face ID or LiDAR on the back of your device. Please install DeepSi only on compatible devices."), preferredStyle: .alert)
            lastAlert.addAction(UIAlertAction(title: String(localized: "Dismiss"), style: .cancel, handler: { (_) in
                 }))
            self.present(lastAlert, animated: true, completion: nil)
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: device!)
            if(self.captureSession?.canAddInput(input))!{
                self.captureSession?.addInput(input)
                if(self.captureSession?.canAddOutput(self.depthOutput!))!{
                    self.captureSession?.addOutput(self.depthOutput!)
                }
            }
            // Lock the device onto the (video, depth) format pair with the
            // highest depth frame rate — 30 fps on LiDAR hardware; see the
            // format inventory in DepthCaptureFormat.swift.
            DepthFormatPicker.configureForMaxDepthRate(device!)
        } catch {
            #if DEBUG
            print("Depth Capture Init Failed")
            #endif
        }
        DispatchQueue(label: "depth-backgroun", qos: .background).async {
            self.captureSession?.startRunning()
        }
    }
    
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        self.imageView.frame = CGRect(origin: .zero, size: size)
    }
    
   override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
       self.stopRecording()
   }
    
    @objc func toggleCamera() {
        if (self.rearCamera) {
            self.rearCamera = false
        } else {
            self.rearCamera = true
        }
        self.startCapture()
    }
    
    @objc func startRecording() {
        self.dataOutputQueue.async {
            self.frames = []
            self.frameClock = DepthFrameClock()
            self.recording = true
        }
        self.audioRecorder.start()
    }

    @objc func stopRecording() {
        // Snapshot the recording state on the capture queue — its sync
        // domain — so no frame append races the hand-off to the writer.
        var captured: [[String:Any]] = []
        #if DEBUG
        var wasRecording = false
        #endif
        self.dataOutputQueue.sync {
            #if DEBUG
            wasRecording = self.recording
            #endif
            self.recording = false
            captured = self.frames
            self.frames = []
        }
        #if DEBUG
        // No sensor in the simulator: give a UI-test recording deterministic
        // frames of the current still so the real VideoWriter path runs.
        if wasRecording, captured.isEmpty, UITestMode.isActive, let still = self.imageView.image {
            captured = UITestMode.syntheticFrames(from: still)
        }
        #endif
        self.audioRecorder.stop { audioUrl in
            if captured.count > 0 {
                // Honest metadata: encode at the rate the sensor actually
                // delivered (hardware max 30 fps via AVCaptureDepthDataOutput).
                // Frames carry their real delivery PTS either way, so motion
                // always plays at true speed.
                let firstSeconds = (captured.first?["time"] as? CMTime)?.seconds ?? 0
                let lastSeconds = (captured.last?["time"] as? CMTime)?.seconds ?? 0
                let measuredFPS = DepthFrameClock.measuredFPS(frameCount: captured.count, firstSeconds: firstSeconds, lastSeconds: lastSeconds)
                self.videoWriter.saveVideo(imageArray: captured, fps: measuredFPS, size: self.view.frame.size, audio: audioUrl) { url, error in
                    if error != nil {
                        #if DEBUG
                        print(error.debugDescription)
                        #endif
                    }
                    guard let videoUrl = url else {
                        Self.removeTemporaryMedia(audioUrl)
                        return
                    }
                    self.photoManager.save(videoUrl) { saved, error in
                        // The capture now lives in Photos (or the save failed):
                        // don't leave the raw recording and mic audio in tmp.
                        Self.removeTemporaryMedia(videoUrl, audioUrl)
                        if error != nil {
                            #if DEBUG
                            print(error.debugDescription)
                            #endif
                        }
                        if saved {
                            // Track successful depth video capture for app store rating
                            self.noteSuccessfulCapture()

                            DispatchQueue.main.async {
                                self.imageView.image = self.imageView.image?.withColor(.white)
                            }
                        }
                    }
                }
            } else {
                Self.removeTemporaryMedia(audioUrl)
                #if DEBUG
                print("Zero frames captured")
                #endif
            }
        }
    }

    /// Deletes intermediate recordings (mic audio, composed mp4) from the
    /// temp directory once they are no longer needed.
    static func removeTemporaryMedia(_ urls: URL?...) {
        for case let url? in urls {
            try? FileManager.default.removeItem(at: url)
        }
    }
    
    @objc func capturePicture() {
        guard let image = self.imageView.image else { return }
        photoManager.save(image) { saved, error in
            if saved {
                // Track successful depth photo capture for app store rating
                self.noteSuccessfulCapture()

                DispatchQueue.main.async {
                    self.imageView.image = image.withColor(.white)
                }
            }
        }
    }
    
    @objc func nextColor() { self.stepColor(forward: true) }

    @objc func previousColor() { self.stepColor(forward: false) }

    /// A swipe moves through everything unlocked. Someone who has bought nothing sees the store after the last free
    /// theme; everyone else wraps round.
    private func stepColor(forward: Bool) {
        let session = LookSession.shared
        switch LookRules.step(from: self.look, forward: forward, custom: session.custom, owned: ProStore.shared.owned) {
        case .move(let look):
            self.look = look
            session.select(look, tellLiveView: false)
            self.renderScreenshotSceneIfNeeded()
        case .offer:
            NotificationCenter.default.post(name: ProAccess.showSheetNotification, object: nil)
        }
    }
}
