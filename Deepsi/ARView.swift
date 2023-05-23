import Foundation
import ARKit
import RealityKit
import SwiftUI

struct ARDepthView: UIViewControllerRepresentable {
   typealias UIViewControllerType = DepthMapViewController
   
   func makeUIViewController(context: Context) -> DepthMapViewController {
      return DepthMapViewController()
   }
   func updateUIViewController(_ uiViewController:
                               ARDepthView.UIViewControllerType, context:
   UIViewControllerRepresentableContext<ARDepthView>) { }
}


class DepthMapViewController: UIViewController, ARSessionDelegate {
    var arView: ARView = ARView(frame: .zero)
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
    var color: UIColor = .blue
    var photoManager: PhotoManager = PhotoManager(albumName: "DeepSi")
    
    var orientation: UIInterfaceOrientation {
        guard let orientation = UIApplication.shared.mainWindow?.windowScene?.interfaceOrientation else {
            fatalError()
        }
        return orientation
    }
    override func viewWillAppear(_ animated: Bool) {
        self.imageView.frame = self.viewIfLoaded?.frame ?? .zero
        self.view.addSubview(self.imageView)
    }
   override func viewDidLoad() {
      super.viewDidLoad()
       
       arView.session.delegate = self
       runRearCamera()
       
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
   }
    
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        self.imageView.frame = CGRect(origin: .zero, size: size)
    }
    
   override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
       self.stopRecording()
      arView.session.pause()
   }
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        DispatchQueue.main.async {
            guard let image = session.currentFrame?.depthMapTransformedImage(orientation: self.orientation, viewPort: self.viewIfLoaded?.frame ?? .zero, colorTheme: self.color, rearCamera: self.rearCamera) else { return }
            if(self.recording) {
                let scale = CMTimeScale(60)
                let frameTime = CMTime(value: CMTimeValue((session.currentFrame?.timestamp)! * Double(scale)), timescale: scale)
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
    
    func runRearCamera() {
        self.rearCamera = true
        arView.session.pause()
         let configuration = ARWorldTrackingConfiguration()
         
         configuration.environmentTexturing = .automatic
         if type(of: configuration).supportsFrameSemantics(.smoothedSceneDepth) {
            configuration.frameSemantics = .smoothedSceneDepth
         }
         arView.session.run(configuration)
    }
    
    func runFrontCamera() {
        self.rearCamera = false
        arView.session.pause()
         let configuration = ARFaceTrackingConfiguration()
        configuration.isWorldTrackingEnabled = true
        configuration.maximumNumberOfTrackedFaces = 10
        arView.session.run(configuration)
    }
    
    @objc func toggleCamera() {
        if (self.rearCamera) {
            runFrontCamera()
        } else {
            runRearCamera()
        }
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
                        print(error.debugDescription)
                    }
                    guard let videoUrl = url else { return }
                    self.photoManager.save(videoUrl) { saved, error in
                        if error != nil {
                            print(error.debugDescription)
                        }
                        if saved {
                            DispatchQueue.main.async {
                                self.imageView.image = self.imageView.image?.withColor(.white)
                            }
                        }
                        self.frames = []
                    }
                }
            } else {
                print("Zero frames captured")
            }
        }
    }
    
    @objc func capturePicture() {
        guard let image = self.imageView.image else { return }
        photoManager.save(image) { saved, error in
            if saved {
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
    }
    
    @objc func previousColor() {
        var currentColorPosition = self.colors.firstIndex(of: self.color) ?? self.colors.count
        if currentColorPosition - 1 < 0 {
            currentColorPosition = self.colors.count
        }
        self.color = self.colors[currentColorPosition - 1]
    }
}
