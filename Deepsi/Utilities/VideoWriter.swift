//
//  VideoWriter.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//
//  Composes an in-memory array of UIImage frames (plus an optional audio
//  track) into an .mp4. This is an OFFLINE composition — every frame is
//  already in memory — so the writer input must NOT be configured as a
//  real-time source: real-time mode lets AVFoundation silently drop frames
//  under encoder pressure, which loses frames and breaks the input order.
//  Frames are appended strictly by array index and every append is checked,
//  so the output frame sequence is exactly the input sequence or the write
//  fails with an error.
//
import AVKit

class VideoWriter {
    var pixelBufferAdaptor:AVAssetWriterInputPixelBufferAdaptor?
    var assetWriter:AVAssetWriter?;
    var assetReader:AVAssetReader?;
    var videoDone: Bool = false;
    var audioDone: Bool = false;
    var audioUrl: URL?
    var fileNamer: FileNamer = FileNamer()

    // MARK: - Encode settings

    /// Average H.264 bitrate budget: ~0.2 bits per pixel per frame.
    static let bitsPerPixelPerFrame: Double = 0.2
    /// Never encode below this average bitrate, regardless of resolution.
    static let minimumAverageBitRate: Int = 1_000_000

    /// Explicit high-quality H.264 settings sized to the SOURCE frames:
    /// output dimensions always equal the requested (source) dimensions —
    /// no preset capping or implicit downscale — and the average bitrate is
    /// scaled to resolution and frame rate (~0.2 bits/pixel/frame with a
    /// 1 Mbps floor) so composed videos keep the original image quality
    /// instead of AVFoundation's low default bitrate. BT.709 color
    /// properties are pinned so colors survive the round trip.
    static func videoOutputSettings(size: CGSize, fps: Int) -> [String: Any] {
        let width = max(2, Int(size.width.rounded()))
        let height = max(2, Int(size.height.rounded()))
        let frameRate = max(1, fps)
        let targetBitRate = Int(bitsPerPixelPerFrame * Double(width) * Double(height) * Double(frameRate))
        return [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(minimumAverageBitRate, targetBitRate),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: frameRate,
                AVVideoMaxKeyFrameIntervalKey: frameRate,
                AVVideoAllowFrameReorderingKey: false,
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
    }

    private static func writerError(code: Int, _ message: String) -> NSError {
        NSError(domain: "VideoWriter", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    public func saveVideo(imageArray:[[String:Any]], fps:Int, size:CGSize, audio: URL?, completion: @escaping (URL?, Error?) -> ()) {
        // An empty frame array can't produce a video — fail gracefully instead
        // of force-unwrapping the first frame's timestamp later and crashing.
        guard !imageArray.isEmpty else {
            completion(nil, Self.writerError(code: -2, "No frames to write"))
            return
        }
        self.audioUrl = audio
        self.videoDone = false;
        self.audioDone = false;
        let videoURL = fileNamer.new(name: "Video", ext: "mp4")
        self.prepareWriterAndInput(imageArray:imageArray, fps: fps, size:size, videoURL: videoURL, completionHandler: { error in
            guard error == nil else {
                // Stop the writer/reader and never leave a partial video (user
                // media) behind in the temp directory.
                self.assetReader?.cancelReading()
                // cancelWriting is valid on a started writer (.writing) and on one
                // that already failed (.failed, which still holds its temp file);
                // it must not be called before startWriting (audio errors can
                // surface that early).
                if let status = self.assetWriter?.status, status == .writing || status == .failed {
                    self.assetWriter?.cancelWriting()
                }
                try? FileManager.default.removeItem(at: videoURL)
                // AVFoundation's safe-save sidecar ("<name>.mp4.sb-…") can outlive
                // the cancel; a failed encode must leave nothing behind.
                let dir = videoURL.deletingLastPathComponent()
                let sidecarPrefix = videoURL.lastPathComponent + ".sb-"
                for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where name.hasPrefix(sidecarPrefix) {
                    try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
                }
                completion(nil, error)
                return
            }
            self.assetWriter?.finishWriting(completionHandler: {
                guard let url = self.assetWriter?.outputURL else {
                    #if DEBUG
                    print("video save failed")
                    #endif
                    try? FileManager.default.removeItem(at: videoURL)
                    completion(nil, nil)
                    return }
                if let writtenError = self.assetWriter?.error {
                    #if DEBUG
                    print("AssetWriter Error: \(writtenError)")
                    #endif
                    try? FileManager.default.removeItem(at: url)
                    completion(nil, nil)
                    return
                }
                #if DEBUG
                print("Video was created")
                #endif
                completion(url, nil)
            })
        });
    }

    /// Builds the (non-real-time) video input + pixel buffer adaptor for an
    /// offline composition and attaches it to the asset writer.
    private func makeVideoInput(size: CGSize, fps: Int) -> AVAssetWriterInput {
        let videoInput = AVAssetWriterInput(mediaType: AVMediaType.video, outputSettings: Self.videoOutputSettings(size: size, fps: fps))
        // Offline composition: frames are all in memory. Real-time mode would
        // allow the writer to drop frames under load — never enable it here.
        videoInput.expectsMediaDataInRealTime = false
        let sourceBufferAttributes: [String: Any] = [
            (kCVPixelBufferPixelFormatTypeKey as String): Int(kCVPixelFormatType_32ARGB),
            (kCVPixelBufferWidthKey as String): max(2, Int(size.width.rounded())),
            (kCVPixelBufferHeightKey as String): max(2, Int(size.height.rounded())),
        ]
        self.pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: sourceBufferAttributes)
        return videoInput
    }

    /// Appends frames strictly in array order, one index at a time, pausing
    /// whenever the input back-pressures and resuming at the same index.
    /// Any frame that fails to decode or append aborts the write with an
    /// error — frames are never silently skipped, so the output sequence is
    /// always exactly the input sequence.
    private func appendFramesInOrder(imageArray: [[String: Any]], size: CGSize, videoInput: AVAssetWriterInput, queue: DispatchQueue, onFinish: @escaping (Error?) -> Void) {
        var frameIndex = 0
        var finished = false
        let startTime: CMTime = (imageArray.first?["time"] as? CMTime) ?? .zero
        let finish: (Error?) -> Void = { error in
            guard !finished else { return }
            finished = true
            videoInput.markAsFinished()
            onFinish(error)
        }
        videoInput.requestMediaDataWhenReady(on: queue) {
            while videoInput.isReadyForMoreMediaData && !finished {
                guard frameIndex < imageArray.count else {
                    #if DEBUG
                    print("Video composed: \(imageArray.count) frames in input order")
                    #endif
                    finish(nil)
                    return
                }
                let frame = imageArray[frameIndex]
                guard let currentImage = frame["image"] as? UIImage,
                      let frameTime = frame["time"] as? CMTime else {
                    finish(Self.writerError(code: -3, "Frame \(frameIndex) is missing its image or timestamp"))
                    return
                }
                guard let pixelBuffer = self.createPixelBuffer(from: currentImage, size: size) else {
                    finish(Self.writerError(code: -4, "Couldn't create a pixel buffer for frame \(frameIndex)"))
                    return
                }
                let presentationTime = frameTime - startTime
                guard self.pixelBufferAdaptor?.append(pixelBuffer, withPresentationTime: presentationTime) == true else {
                    finish(self.assetWriter?.error ?? Self.writerError(code: -5, "Failed to append frame \(frameIndex)"))
                    return
                }
                frameIndex += 1
            }
        }
    }

    private func prepareWriterAndInput(imageArray:[[String:Any]], fps: Int, size:CGSize, videoURL:URL, completionHandler:@escaping(Error?)->()) {

        do {
            self.assetWriter = try AVAssetWriter(outputURL: videoURL, fileType: AVFileType.mp4)
            if let audioUrl = self.audioUrl {
                let audioAsset = AVURLAsset(url: audioUrl)
                do {
                    self.assetReader = try AVAssetReader(asset: audioAsset)
                } catch {
                    self.assetReader = nil
                }
                guard let reader = assetReader else {
                    completionHandler(Self.writerError(code: -1, "Couldn't read the audio file"))
                    return
                }
                audioAsset.loadTracks(withMediaType: .audio) {audioTracks, error in
                    #if DEBUG
                    print("using Audio Track")
                    #endif
                    guard error == nil else {
                        #if DEBUG
                        print("Error loading Audio Tracks " + error.debugDescription)
                        #endif
                        completionHandler(error)
                        return
                    }
                    guard let audioTrack = audioTracks?.first else {
                        #if DEBUG
                        print("Missing Audio Track in Audio File")
                        #endif
                        completionHandler(Self.writerError(code: -1, "Missing audio track in audio file"))
                        return
                    }

                    let assetReaderAudioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
                        AVFormatIDKey: kAudioFormatLinearPCM,
                        AVSampleRateKey: 44100
                    ])


                    if reader.canAdd(assetReaderAudioOutput){
                        reader.add(assetReaderAudioOutput)
                    }else{
                        #if DEBUG
                        print("Couldn't add audio output reader")
                        #endif
                        completionHandler(Self.writerError(code: -1, "Couldn't add audio output reader"))
                        return
                    }
                    let audioInput = AVAssetWriterInput(mediaType: AVMediaType.audio, outputSettings: [
                                                            AVFormatIDKey: kAudioFormatMPEG4AAC,
                                                            AVSampleRateKey: 44100.0,
                                                            AVNumberOfChannelsKey: 2,
                                                            AVEncoderBitRateKey: 128000]
                    )
                    self.assetWriter?.add(audioInput)
                    let videoInputQueue = DispatchQueue(label: "videoQueue")
                    let audioInputQueue = DispatchQueue(label: "audioQueue")
                    let videoInput = self.makeVideoInput(size: size, fps: fps)
                    self.assetWriter!.add(videoInput)
                    self.assetWriter!.shouldOptimizeForNetworkUse = true
                    self.assetWriter?.startWriting();
                    reader.startReading()
                    self.assetWriter?.startSession(atSourceTime: CMTime.zero);
                    audioInput.requestMediaDataWhenReady(on: audioInputQueue) {
                        while(audioInput.isReadyForMoreMediaData){
                            let sample = assetReaderAudioOutput.copyNextSampleBuffer()
                            if (sample != nil){
                                audioInput.append(sample!)
                            }else{
                                audioInput.markAsFinished()
                                reader.cancelReading()
                                #if DEBUG
                                print("Audio track finished being read")
                                #endif
                                DispatchQueue.main.async {
                                    self.audioDone = true
                                    if (self.videoDone && self.audioDone) {
                                        completionHandler(nil);
                                    }
                                }
                                break;
                            }
                        }
                    }
                    self.appendFramesInOrder(imageArray: imageArray, size: size, videoInput: videoInput, queue: videoInputQueue) { error in
                        DispatchQueue.main.async {
                            if let error {
                                completionHandler(error)
                                return
                            }
                            self.videoDone = true
                            if (self.videoDone && self.audioDone) {
                                completionHandler(nil);
                            }
                        }
                    }
                }
            } else {
                let videoInput = self.makeVideoInput(size: size, fps: fps)
                self.assetWriter!.add(videoInput)
                self.assetWriter!.shouldOptimizeForNetworkUse = true
                self.assetWriter!.startWriting();
                self.assetWriter!.startSession(atSourceTime: CMTime.zero);

                let videoInputQueue = DispatchQueue(label: "videoQueue")
                self.appendFramesInOrder(imageArray: imageArray, size: size, videoInput: videoInput, queue: videoInputQueue) { error in
                    DispatchQueue.main.async {
                        if let error {
                            completionHandler(error)
                            return
                        }
                        self.videoDone = true
                        if (self.videoDone) {
                            completionHandler(nil);
                        }
                    }
                }
            }
        }
        catch {
            #if DEBUG
            print("Failed to create assetWritter with error : \(error)");
            #endif
            completionHandler(error);
        }
    }

    /// Renders a frame into a pixel buffer at the WRITER's dimensions (not
    /// the frame's own), so every buffer matches the adaptor/output settings
    /// exactly — appends can't fail on size mismatch and the encoder never
    /// has to rescale.
    private func createPixelBuffer(from image: UIImage, size: CGSize) -> CVPixelBuffer? {
        let width = max(2, Int(size.width.rounded()))
        let height = max(2, Int(size.height.rounded()))
        let attrs = [kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue, kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue] as CFDictionary
        var pixelBuffer : CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32ARGB, attrs, &pixelBuffer)
        guard (status == kCVReturnSuccess) else {
            return nil
        }

        CVPixelBufferLockBaseAddress(pixelBuffer!, CVPixelBufferLockFlags(rawValue: 0))
        let pixelData = CVPixelBufferGetBaseAddress(pixelBuffer!)

        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: pixelData, width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer!), space: rgbColorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)

        context?.translateBy(x: 0, y: CGFloat(height))
        context?.scaleBy(x: 1.0, y: -1.0)

        UIGraphicsPushContext(context!)
        image.draw(in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        UIGraphicsPopContext()
        CVPixelBufferUnlockBaseAddress(pixelBuffer!, CVPixelBufferLockFlags(rawValue: 0))

        return pixelBuffer
    }
}
