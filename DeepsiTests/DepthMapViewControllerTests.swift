//
//  DepthMapViewControllerTests.swift
//  DeepsiTests
//
//  The capture controller's recording / photo state machine, driven
//  without camera hardware: startCapture is stubbed by a subclass, frames
//  are fed through handleColorizedFrame on the real capture queue, and the
//  VideoWriter / AudioRecorder / Photos library are test doubles.
//

import XCTest
import CoreMedia
import Photos
@testable import Deepsi

// MARK: - Doubles

final class StubCaptureDepthMapViewController: DepthMapViewController {
    private(set) var startCaptureCount = 0
    override func startCapture() { startCaptureCount += 1 }
}

final class SpyVideoWriter: VideoWriter {
    struct Call {
        let frames: [[String: Any]]
        let fps: Int
        let size: CGSize
        let audio: URL?
    }
    private(set) var calls: [Call] = []
    var result: (URL?, Error?) = (URL(fileURLWithPath: "/tmp/DEEPSI-Video-test.mp4"), nil)

    override func saveVideo(imageArray: [[String: Any]], fps: Int, size: CGSize, audio: URL?, completion: @escaping (URL?, Error?) -> ()) {
        calls.append(Call(frames: imageArray, fps: fps, size: size, audio: audio))
        completion(result.0, result.1)
    }
}

final class SpyAudioRecorder: AudioRecorder {
    // nonisolated(unsafe): AudioRecorder inherits Sendable via NSObject /
    // AVAudioRecorderDelegate; the spy is only touched from the test thread.
    nonisolated(unsafe) private(set) var startCount = 0
    nonisolated(unsafe) private(set) var stopCount = 0
    nonisolated(unsafe) var recordedURL: URL? = URL(fileURLWithPath: "/tmp/DEEPSI-Audio-test.m4a")

    override func start() { startCount += 1 }
    override func stop(completion: @escaping (URL?) -> Void) {
        stopCount += 1
        completion(recordedURL)
    }
}

// MARK: - Helpers

func solidImage(_ color: UIColor, size: CGSize = CGSize(width: 8, height: 8)) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
        color.setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
    }
}

/// RGBA of the centre pixel, 0...255.
func centerPixel(_ image: UIImage) -> [UInt8] {
    guard let cg = image.cgImage else { return [] }
    var pixel = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: -CGFloat(cg.width / 2), y: -CGFloat(cg.height / 2),
                            width: CGFloat(cg.width), height: CGFloat(cg.height)))
    return pixel
}

final class DepthMapViewControllerTests: XCTestCase {

    private var vc: StubCaptureDepthMapViewController!
    private var writer: SpyVideoWriter!
    private var recorder: SpyAudioRecorder!
    private var library: FakePhotoLibrary!
    private var defaults: UserDefaults!
    private let suite = "DepthMapViewControllerTests"
    private let significantKey = "AppStoreRating_SignificantActionCount"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        DeepsiSettings.defaults = defaults
        drainMain() // captures an earlier test left queued count before the reset, not into this test
        AppStoreRatingManager.shared.resetForTesting()

        vc = StubCaptureDepthMapViewController()
        vc.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        writer = SpyVideoWriter()
        recorder = SpyAudioRecorder()
        library = FakePhotoLibrary()
        library.existingAlbum = PHAssetCollection.transientAssetCollection(with: [], title: "DeepSi")
        vc.videoWriter = writer
        vc.audioRecorder = recorder
        vc.photoManager = PhotoManager(albumName: "DeepSi", library: library)
    }

    override func tearDown() {
        drainMain()
        vc = nil
        DeepsiSettings.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        AppStoreRatingManager.shared.resetForTesting()
        super.tearDown()
    }

    // MARK: helpers

    private func deliver(_ image: UIImage, at seconds: Double) {
        vc.dataOutputQueue.sync { vc.handleColorizedFrame(image, deliveredSeconds: seconds) }
    }

    /// startRecording hops onto the capture queue asynchronously; wait for it.
    private func startRecording() {
        vc.startRecording()
        vc.dataOutputQueue.sync {}
    }

    /// Drains main-queue work enqueued so far (the UIImageView updates).
    private func drainMain() {
        let exp = expectation(description: "main drained")
        DispatchQueue.main.async { exp.fulfill() }
        wait(for: [exp], timeout: 5)
    }

    private var significantActions: Int { UserDefaults.standard.integer(forKey: significantKey) }

    // MARK: - Loading

    func testViewDidLoadStartsCaptureOnce() {
        XCTAssertEqual(vc.startCaptureCount, 1, "viewDidLoad must start the capture session")
    }

    func testLiveFramesAreShownInTheImageView() {
        let frame = solidImage(.red)
        deliver(frame, at: 1)
        drainMain()
        XCTAssertTrue(vc.imageView.image === frame)
    }

    // MARK: - Recording state machine

    func testFramesAreAppendedOnlyBetweenStartAndStop() {
        let before = solidImage(.black), a = solidImage(.red), b = solidImage(.green), c = solidImage(.blue), after = solidImage(.white)

        deliver(before, at: 0.5)
        startRecording()
        XCTAssertEqual(recorder.startCount, 1, "mic recording starts with the video")
        deliver(a, at: 1.0)
        deliver(b, at: 1.1)
        deliver(c, at: 1.2)
        vc.stopRecording()
        deliver(after, at: 1.3)

        XCTAssertEqual(writer.calls.count, 1)
        let frames = writer.calls[0].frames
        XCTAssertEqual(frames.count, 3, "only frames delivered while recording are written")
        XCTAssertTrue(frames[0]["image"] as? UIImage === a)
        XCTAssertTrue(frames[1]["image"] as? UIImage === b)
        XCTAssertTrue(frames[2]["image"] as? UIImage === c)
        XCTAssertEqual(frames.map { ($0["time"] as? CMTime)?.value }, [600, 660, 720],
                       "frames carry their real delivery PTS on the 600 timescale")
        XCTAssertFalse(vc.recording)
        vc.dataOutputQueue.sync {}
        XCTAssertTrue(vc.frames.isEmpty, "frames after stop must not accumulate")
    }

    func testStopRecordingPassesMeasuredFpsViewSizeAndMicAudio() {
        startRecording()
        // 4 frames over 0.3 s => 3 intervals / 0.3 s = 10 fps.
        for (i, t) in [2.0, 2.1, 2.2, 2.3].enumerated() {
            deliver(solidImage(UIColor(white: CGFloat(i) / 4, alpha: 1)), at: t)
        }
        vc.stopRecording()

        XCTAssertEqual(recorder.stopCount, 1)
        XCTAssertEqual(writer.calls.first?.fps, 10)
        XCTAssertEqual(writer.calls.first?.size, CGSize(width: 390, height: 844))
        XCTAssertEqual(writer.calls.first?.audio, recorder.recordedURL)
    }

    func testDuplicateAndOutOfOrderTimestampsAreSkipped() {
        startRecording()
        deliver(solidImage(.red), at: 1.0)
        deliver(solidImage(.green), at: 1.0)   // duplicate
        deliver(solidImage(.blue), at: 0.9)    // out of order
        deliver(solidImage(.cyan), at: 1.1)
        vc.stopRecording()
        XCTAssertEqual(writer.calls.first?.frames.count, 2)
    }

    func testZeroFrames_writerIsNeverCalled() {
        startRecording()
        vc.stopRecording()
        XCTAssertEqual(recorder.stopCount, 1, "the mic must still be stopped")
        XCTAssertTrue(writer.calls.isEmpty)
        XCTAssertFalse(library.calls.contains(.auth), "nothing to save")
    }

    func testWriterError_photosAreNeverTouched() {
        writer.result = (nil, NSError(domain: "VideoWriter", code: -5))
        startRecording()
        deliver(solidImage(.red), at: 1)
        vc.stopRecording()
        XCTAssertEqual(writer.calls.count, 1)
        XCTAssertFalse(library.calls.contains(.auth))
        XCTAssertEqual(significantActions, 0)
    }

    func testWriterNilURL_photosAreNeverTouched() {
        writer.result = (nil, nil)
        startRecording()
        deliver(solidImage(.red), at: 1)
        vc.stopRecording()
        XCTAssertFalse(library.calls.contains(.auth))
    }

    func testSuccessfulVideoSave_addsToAlbum_countsSignificantAction_andFlashes() {
        let live = solidImage(.black)
        vc.imageView.image = live
        startRecording()
        deliver(solidImage(.red), at: 1)
        deliver(solidImage(.red), at: 2)
        drainMain() // live-view updates from deliver()
        vc.imageView.image = live
        vc.stopRecording()

        XCTAssertEqual(library.calls.last, .addVideo(writer.result.0!, albumTitle: "DeepSi"))
        drainMain()
        XCTAssertEqual(significantActions, 1)
        let flashed = vc.imageView.image
        XCTAssertFalse(flashed === live, "a saved video flashes the live view")
        XCTAssertEqual(flashed.map(centerPixel)?.prefix(3).map { $0 > 250 }, [true, true, true],
                       "the flash is white")
    }

    func testFailedVideoSave_doesNotCountOrFlash() {
        library.addResult = (false, NSError(domain: "PHPhotosErrorDomain", code: 1))
        let live = solidImage(.black)
        startRecording()
        deliver(solidImage(.red), at: 1)
        drainMain()
        vc.imageView.image = live
        vc.stopRecording()
        drainMain()
        XCTAssertEqual(significantActions, 0)
        XCTAssertTrue(vc.imageView.image === live)
    }

    func testRestartingRecordingResetsFramesAndClock() {
        startRecording()
        deliver(solidImage(.red), at: 5)
        deliver(solidImage(.red), at: 6)
        vc.stopRecording()

        startRecording()
        // Earlier than the previous recording's last PTS: only accepted if
        // the frame clock was reset.
        deliver(solidImage(.green), at: 1)
        vc.stopRecording()

        XCTAssertEqual(writer.calls.count, 2)
        XCTAssertEqual(writer.calls[1].frames.count, 1)
        XCTAssertEqual((writer.calls[1].frames[0]["time"] as? CMTime)?.value, 600)
    }

    func testViewWillDisappearStopsAnActiveRecording() {
        startRecording()
        deliver(solidImage(.red), at: 1)
        vc.viewWillDisappear(false)
        XCTAssertFalse(vc.recording)
        XCTAssertEqual(writer.calls.count, 1)
        XCTAssertEqual(recorder.stopCount, 1)
    }

    // MARK: - Photo capture

    func testCapturePictureWithNoImage_doesNothing() {
        vc.imageView.image = nil
        vc.capturePicture()
        XCTAssertTrue(library.calls.filter { $0 != .fetch("DeepSi") }.isEmpty)
        XCTAssertEqual(significantActions, 0)
    }

    func testCapturePicture_savesExactlyTheShownFrame_countsAndFlashes() {
        let shown = solidImage(.blue)
        vc.imageView.image = shown
        vc.capturePicture()

        XCTAssertEqual(library.addedImages.count, 1)
        XCTAssertTrue(library.addedImages.first === shown)
        XCTAssertEqual(library.calls.last, .addImage(albumTitle: "DeepSi"))
        drainMain()
        XCTAssertEqual(significantActions, 1)
        let flashed = vc.imageView.image
        XCTAssertFalse(flashed === shown)
        XCTAssertEqual(flashed.map(centerPixel)?.prefix(3).map { $0 > 250 }, [true, true, true])
    }

    func testCapturePicture_deniedPhotos_noCountNoFlash() {
        library.status = .denied
        let shown = solidImage(.blue)
        vc.imageView.image = shown
        vc.capturePicture()
        drainMain()
        XCTAssertTrue(library.addedImages.isEmpty)
        XCTAssertEqual(significantActions, 0)
        XCTAssertTrue(vc.imageView.image === shown)
    }

    // MARK: - Camera toggle

    func testToggleCameraFlipsLensAndRestartsCapture() {
        XCTAssertTrue(vc.rearCamera, "starts on the rear camera")
        vc.toggleCamera()
        XCTAssertFalse(vc.rearCamera)
        XCTAssertEqual(vc.startCaptureCount, 2)
        vc.toggleCamera()
        XCTAssertTrue(vc.rearCamera)
        XCTAssertEqual(vc.startCaptureCount, 3)
    }
}
