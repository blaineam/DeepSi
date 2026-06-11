//
//  VideoWriter.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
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

    public func saveVideo(imageArray:[[String:Any]], fps:Int, size:CGSize, audio: URL?, completion: @escaping (URL?, Error?) -> ()) {
        // An empty frame array can't produce a video — fail gracefully instead
        // of force-unwrapping the first frame's timestamp later and crashing.
        guard !imageArray.isEmpty else {
            completion(nil, NSError(domain: "VideoWriter", code: -2, userInfo: [NSLocalizedDescriptionKey: "No frames to write"]))
            return
        }
        self.audioUrl = audio
        self.videoDone = false;
        self.audioDone = false;
        let videoURL = fileNamer.new(name: "Video", ext: "mp4")
        self.prepareWriterAndInput(imageArray:imageArray, size:size, videoURL: videoURL, completionHandler: { error in
            guard error == nil else {
                completion(nil, error)
                return
            }
            self.assetWriter?.finishWriting(completionHandler: {
                guard let url = self.assetWriter?.outputURL else {
                    #if DEBUG
                    print("video save failed")
                    #endif
                    completion(nil, nil)
                    return }
                if let writtenError = self.assetWriter?.error {
                    #if DEBUG
                    print("AssetWriter Error: \(writtenError)")
                    #endif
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
    
    private func prepareWriterAndInput(imageArray:[[String:Any]], size:CGSize, videoURL:URL, completionHandler:@escaping(Error?)->()) {
        
        do {
            self.assetWriter = try AVAssetWriter(outputURL: videoURL, fileType: AVFileType.mp4)
            if let audioUrl = self.audioUrl {
                let audioAsset = AVURLAsset(url: audioUrl)
                do {
                    self.assetReader = try AVAssetReader(asset: audioAsset)
                } catch {
                    self.assetReader = nil
                }
                guard let reader = assetReader else { return }
                audioAsset.loadTracks(withMediaType: .audio) {audioTracks, error in
                    #if DEBUG
                    print("using Audio Track")
                    #endif
                    guard error == nil else {
                        #if DEBUG
                        print("Error loading Audio Tracks " + error.debugDescription)
                        #endif
                        return
                    }
                    guard let audioTrack = audioTracks?.first else {
                        #if DEBUG
                        print("Missing Audio Track in Audio File")
                        #endif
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
                        completionHandler(NSError(domain: "VideoWriter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Couldn't add audio output reader"]))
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
                    let videoOutputSettings: Dictionary<String, Any> = [
                        AVVideoCodecKey : AVVideoCodecType.h264,
                        AVVideoWidthKey : size.width,
                        AVVideoHeightKey : size.height,
                    ];
                    let videoInput  = AVAssetWriterInput (mediaType: AVMediaType.video, outputSettings: videoOutputSettings)
                    videoInput.expectsMediaDataInRealTime = true
                    self.assetWriter!.add(videoInput)
                    self.assetWriter!.shouldOptimizeForNetworkUse = true
                    let sourceBufferAttributes:[String : Any] = [
                        (kCVPixelBufferPixelFormatTypeKey as String): Int(kCVPixelFormatType_32ARGB),
                        (kCVPixelBufferWidthKey as String): Float(size.width),
                        (kCVPixelBufferHeightKey as String): Float(size.height)] as [String : Any]
                    self.pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: sourceBufferAttributes);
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
                    videoInput.requestMediaDataWhenReady(on: videoInputQueue) {
                        var currentframeTime:CMTime = CMTime.zero;
                        let startTime:CMTime = (imageArray.first)!["time"] as! CMTime;
                        imageArray.forEach { frame in
                            while(!videoInput.isReadyForMoreMediaData) {
                                #if DEBUG
                                print("waiting to write more video data")
                                #endif
                            }
                            let currentImage:UIImage = frame["image"] as! UIImage;
                            let currentCGImage:CGImage? = currentImage.cgImage;
                            guard currentCGImage != nil else {
                                #if DEBUG
                                print("No CGImage in frame")
                                #endif
                                return
                            }
                            guard let pixelBuffer = self.createPixelBufferFromUIImage(image: currentImage) else {
                                #if DEBUG
                                print("PixelBufer Failed Creation")
                                #endif
                                return
                            }
                            currentframeTime = frame["time"] as! CMTime - startTime;
                            self.pixelBufferAdaptor!.append(pixelBuffer, withPresentationTime: currentframeTime);
                        }
                        #if DEBUG
                        print("Video created with a duration of: \(currentframeTime.seconds) Seconds")
                        #endif
                        videoInput.markAsFinished()
                        DispatchQueue.main.async {
                            self.videoDone = true
                            if (self.videoDone && self.audioDone) {
                                completionHandler(nil);
                            }
                        }
                    }
                }
            } else {
                let videoOutputSettings: Dictionary<String, Any> = [
                    AVVideoCodecKey : AVVideoCodecType.h264,
                    AVVideoWidthKey : size.width,
                    AVVideoHeightKey : size.height,
                ];
                let videoInput  = AVAssetWriterInput (mediaType: AVMediaType.video, outputSettings: videoOutputSettings)
                videoInput.expectsMediaDataInRealTime = true
                self.assetWriter!.add(videoInput)
                self.assetWriter!.shouldOptimizeForNetworkUse = true
                let sourceBufferAttributes:[String : Any] = [
                    (kCVPixelBufferPixelFormatTypeKey as String): Int(kCVPixelFormatType_32ARGB),
                    (kCVPixelBufferWidthKey as String): Float(size.width),
                    (kCVPixelBufferHeightKey as String): Float(size.height)] as [String : Any]
                self.pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: sourceBufferAttributes);
                self.assetWriter!.startWriting();
                self.assetWriter!.startSession(atSourceTime: CMTime.zero);
                
                let videoInputQueue = DispatchQueue(label: "videoQueue")
                videoInput.requestMediaDataWhenReady(on: videoInputQueue) {
                    var currentframeTime:CMTime = CMTime.zero;
                    let startTime:CMTime = (imageArray.first)!["time"] as! CMTime;
                    imageArray.forEach { frame in
                        while(!videoInput.isReadyForMoreMediaData) {
                            #if DEBUG
                            print("waiting to write more video data")
                            #endif
                        }
                        let currentImage:UIImage = frame["image"] as! UIImage;
                        let currentCGImage:CGImage? = currentImage.cgImage;
                        guard currentCGImage != nil else {
                            #if DEBUG
                            print("No CGImage in frame")
                            #endif
                            return
                        }
                        guard let pixelBuffer = self.createPixelBufferFromUIImage(image: currentImage) else {
                            #if DEBUG
                            print("PixelBufer Failed Creation")
                            #endif
                            return
                        }
                        currentframeTime = frame["time"] as! CMTime - startTime;
                        self.pixelBufferAdaptor!.append(pixelBuffer, withPresentationTime: currentframeTime);
                    }
                    #if DEBUG
                    print("Video created with a duration of: \(currentframeTime.seconds) Seconds")
                    #endif
                    videoInput.markAsFinished()
                    DispatchQueue.main.async {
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
    
    private func createPixelBufferFromUIImage(image:UIImage) -> CVPixelBuffer? {
        let attrs = [kCVPixelBufferCGImageCompatibilityKey: kCFBooleanTrue, kCVPixelBufferCGBitmapContextCompatibilityKey: kCFBooleanTrue] as CFDictionary
        var pixelBuffer : CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, Int(image.size.width), Int(image.size.height), kCVPixelFormatType_32ARGB, attrs, &pixelBuffer)
        guard (status == kCVReturnSuccess) else {
            return nil
        }
        
        CVPixelBufferLockBaseAddress(pixelBuffer!, CVPixelBufferLockFlags(rawValue: 0))
        let pixelData = CVPixelBufferGetBaseAddress(pixelBuffer!)
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: pixelData, width: Int(image.size.width), height: Int(image.size.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer!), space: rgbColorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)
        
        context?.translateBy(x: 0, y: image.size.height)
        context?.scaleBy(x: 1.0, y: -1.0)
        
        UIGraphicsPushContext(context!)
        image.draw(in: CGRect(x: 0, y: 0, width: image.size.width, height: image.size.height))
        UIGraphicsPopContext()
        CVPixelBufferUnlockBaseAddress(pixelBuffer!, CVPixelBufferLockFlags(rawValue: 0))
        
        return pixelBuffer
    }
}
