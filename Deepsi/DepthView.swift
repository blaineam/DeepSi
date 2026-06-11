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
    var audioRecorder: AudioRecorder = AudioRecorder()
    var imageView: UIImageView = UIImageView()
    var frames: [[String:Any]] = []
    var lastTime: TimeInterval = .zero
    var recording: Bool = false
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
    var color: UIColor = DeepsiSettings.colorTheme.uiColor
    var photoManager: PhotoManager = PhotoManager(albumName: "DeepSi")
    
    var orientation: UIInterfaceOrientation {
        guard let orientation = self.view.window?.windowScene?.effectiveGeometry.interfaceOrientation else {
            return .portrait
        }
        return orientation
    }
    override func viewWillAppear(_ animated: Bool) {
        self.imageView.frame = self.viewIfLoaded?.frame ?? .zero
        self.view.addSubview(self.imageView)
    }
   override func viewDidLoad() {
      super.viewDidLoad()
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

    @objc func colorThemeChanged() {
        self.color = DeepsiSettings.colorTheme.uiColor
    }
    
    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime, connection: AVCaptureConnection) {
        DispatchQueue.main.async {
            guard let image = depthData.depthMapTransformedImage(orientation: self.orientation, viewPort: self.viewIfLoaded?.frame ?? .zero, colorTheme: self.color, rearCamera: self.rearCamera) else { return }
            if(self.recording) {
                let scale = CMTimeScale(60)
                let frameTime = CMTime(value: CMTimeValue(timestamp.seconds * Double(scale)), timescale: scale)
                if self.frames.count == 0 || (self.frames.count > 0 && ((self.frames.last!)["time"] as! CMTime).seconds < frameTime.seconds) {
                    self.frames.append([
                        "image": image,
                        "time": frameTime
                        ])
                }
            }
            self.imageView.image = image
        }
    }
    
    func startCapture() {
        if let capturing = captureSession, capturing.isRunning {
            captureSession?.stopRunning()
        }
        
        self.captureSession = AVCaptureSession()
        self.captureSession?.sessionPreset = .photo
        self.depthOutput = AVCaptureDepthDataOutput()
        self.depthOutput?.connection(with: .depthData)
        let dataOutputQueue = DispatchQueue(label: "data-queue", qos: .userInitiated, attributes: [], autoreleaseFrequency: .workItem)

        self.depthOutput?.setDelegate(self, callbackQueue: dataOutputQueue)
        var device = AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .depthData, position: .back)
        if device == nil {
            device = AVCaptureDevice.default(.builtInDualCamera, for: .depthData, position: .back)
            if device != nil {
                let alert = UIAlertController(title: "Poor Depth Capture Quality", message: "Your device does not have the neccessary technology for True Depth, so it cannot opperate in complete darkness because it relies on comparing the data read from 2 regular rear cameras. This is still supported but with greatly reduced quality.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Ok", style: .default, handler: { (_) in
                     }))
                self.present(alert, animated: true, completion: nil)
            }
        }
        
        if !self.rearCamera {
            device = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .depthData, position: .front)
        }
        
        guard device != nil else {
            let lastAlert = UIAlertController(title: "Incompatible Device", message: "Your device does not appear to have the hardware needed to capture depth videos and photos. Your device needs to have either dual rear cameras, FaceID or LiDAR on the back of your device. Please install DeepSi only on compatible devices.", preferredStyle: .alert)
            lastAlert.addAction(UIAlertAction(title: "Dismiss", style: .cancel, handler: { (_) in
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
        self.frames = []
        self.recording = true
        self.audioRecorder.start()
    }
    
    @objc func stopRecording() {
        self.recording = false
        self.audioRecorder.stop { audioUrl in
            if self.frames.count > 0 {
                self.videoWriter.saveVideo(imageArray: self.frames, fps: 60, size: self.view.frame.size, audio: audioUrl) { url, error in
                    if error != nil {
                        #if DEBUG
                        print(error.debugDescription)
                        #endif
                    }
                    guard let videoUrl = url else { return }
                    self.photoManager.save(videoUrl) { saved, error in
                        if error != nil {
                            #if DEBUG
                            print(error.debugDescription)
                            #endif
                        }
                        if saved {
                            // Track successful depth video capture for app store rating
                            AppStoreRatingManager.shared.incrementSignificantActionCount()
                            AppStoreRatingManager.shared.requestReviewIfAppropriate()

                            DispatchQueue.main.async {
                                self.imageView.image = self.imageView.image?.withColor(.white)
                            }
                        }
                        self.frames = []
                    }
                }
            } else {
                #if DEBUG
                print("Zero frames captured")
                #endif
            }
        }
    }
    
    @objc func capturePicture() {
        guard let image = self.imageView.image else { return }
        photoManager.save(image) { saved, error in
            if saved {
                // Track successful depth photo capture for app store rating
                AppStoreRatingManager.shared.incrementSignificantActionCount()
                AppStoreRatingManager.shared.requestReviewIfAppropriate()

                DispatchQueue.main.async {
                    self.imageView.image = image.withColor(.white)
                }
            }
        }
    }
    
    @objc func nextColor() {
        var currentColorPosition = self.colors.firstIndex(of: self.color) ?? 0
        if currentColorPosition + 1 > self.colors.count - 1 {
            currentColorPosition = -1
        }
        self.color = self.colors[currentColorPosition + 1]
        self.persistColorTheme()
    }

    @objc func previousColor() {
        var currentColorPosition = self.colors.firstIndex(of: self.color) ?? self.colors.count
        if currentColorPosition - 1 < 0 {
            currentColorPosition = self.colors.count
        }
        self.color = self.colors[currentColorPosition - 1]
        self.persistColorTheme()
    }

    private func persistColorTheme() {
        if let theme = DepthColorTheme.matching(self.color) {
            DeepsiSettings.colorTheme = theme
        }
    }
}
