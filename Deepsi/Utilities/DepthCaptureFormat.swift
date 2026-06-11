//
//  DepthCaptureFormat.swift
//  Deepsi
//
//  Format/frame-rate selection and presentation timing for live depth
//  capture.
//
//  Why this exists (QA: "60 fps" recordings measured ~22-24 fps):
//  AVCaptureDepthDataOutput NEVER delivers 60 fps depth. On LiDAR devices
//  (iPhone 12 Pro and later Pro models) the rear LiDAR camera's video
//  formats advertise depth data formats along these lines:
//
//      video 1920x1440 @60 fps  -> hdis/hdep Float16 320x240, max 30 fps
//      video 1920x1080 @60 fps  -> hdis/hdep Float16 320x180, max 30 fps
//      video 3840x2880 (photo)  -> hdis/hdep Float16 768x576, max 24 fps
//      video 4032x3024 (photo)  -> hdis/hdep Float16 320x240, max 24 fps
//
//  i.e. the hardware ceiling for depth streamed through
//  AVCaptureDepthDataOutput is 30 fps; 60 Hz scene depth exists only in
//  ARKit (ARFrame.sceneDepth), which is a different capture stack entirely.
//  The app previously ran `sessionPreset = .photo` and never selected an
//  activeDepthDataFormat, so it sat on a photo-oriented default whose depth
//  delivery tops out below 30 fps. DepthFormatPicker walks the device's
//  format list and locks onto the (video format, depth format) pair with
//  the highest depth frame rate, tie-breaking toward the largest depth map
//  and then the largest video frame.
//

import AVFoundation
import CoreMedia

/// One depth data format supported by a video format. A pure value, so the
/// selection logic is testable without camera hardware.
struct DepthFormatOption: Equatable {
    let maxFrameRate: Double
    let width: Int
    let height: Int
}

/// One AVCaptureDevice video format and the depth formats it supports.
struct VideoFormatOption: Equatable {
    let width: Int
    let height: Int
    let depthOptions: [DepthFormatOption]
}

enum DepthFormatPicker {

    struct Selection: Equatable {
        let videoIndex: Int
        let depthIndex: Int
    }

    /// Picks the (video, depth) format pair that maximizes, in order:
    /// 1. depth max frame rate (sustained capture fps — the whole point),
    /// 2. depth map resolution (visual quality of the rendered depth image),
    /// 3. video frame resolution (sensor coverage).
    /// Returns nil when no format supports depth at all.
    static func bestSelection(from formats: [VideoFormatOption]) -> Selection? {
        var best: Selection?
        var bestKey: (Double, Int, Int) = (-1, -1, -1)
        for (videoIndex, format) in formats.enumerated() {
            for (depthIndex, depth) in format.depthOptions.enumerated() {
                let key = (depth.maxFrameRate, depth.width * depth.height, format.width * format.height)
                if key > bestKey {
                    bestKey = key
                    best = Selection(videoIndex: videoIndex, depthIndex: depthIndex)
                }
            }
        }
        return best
    }

    /// Maps a real capture device's format list into pure options for
    /// `bestSelection(from:)`.
    static func options(for device: AVCaptureDevice) -> [VideoFormatOption] {
        device.formats.map { format in
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let depthOptions = format.supportedDepthDataFormats.map { depthFormat -> DepthFormatOption in
                let depthDims = CMVideoFormatDescriptionGetDimensions(depthFormat.formatDescription)
                let maxRate = depthFormat.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
                return DepthFormatOption(maxFrameRate: maxRate,
                                         width: Int(depthDims.width),
                                         height: Int(depthDims.height))
            }
            return VideoFormatOption(width: Int(dims.width),
                                     height: Int(dims.height),
                                     depthOptions: depthOptions)
        }
    }

    /// Locks the device onto the highest-depth-frame-rate (video, depth)
    /// format pair. Call after the device input is attached — the session
    /// switches itself to `.inputPriority` when activeFormat is set.
    /// No-ops (returning nil) when no depth-capable format exists or the
    /// device can't be locked.
    @discardableResult
    static func configureForMaxDepthRate(_ device: AVCaptureDevice) -> Selection? {
        guard let pick = bestSelection(from: options(for: device)) else { return nil }
        do {
            try device.lockForConfiguration()
        } catch {
            return nil
        }
        device.activeFormat = device.formats[pick.videoIndex]
        device.activeDepthDataFormat = device.formats[pick.videoIndex].supportedDepthDataFormats[pick.depthIndex]
        device.unlockForConfiguration()
        return pick
    }
}

/// Converts the capture pipeline's REAL delivery timestamps into strictly
/// increasing presentation timestamps for the offline VideoWriter, and
/// measures the frame rate that was actually achieved. Frames are stamped
/// with the time they arrived (quantized to a 600-tick timescale, the same
/// video-friendly base the intents pipeline uses) — never an assumed 1/60
/// step — so recordings play back at true speed at whatever rate the depth
/// sensor delivered.
struct DepthFrameClock {

    static let timescale: CMTimeScale = 600

    private(set) var lastTime: CMTime?

    /// Returns the presentation timestamp for a frame delivered at
    /// `seconds`, or nil when the frame would not move time forward
    /// (duplicate or out-of-order delivery) and must be skipped to keep the
    /// writer's PTS strictly increasing.
    mutating func presentationTime(forDeliveredSeconds seconds: Double) -> CMTime? {
        let time = CMTime(value: CMTimeValue((seconds * Double(Self.timescale)).rounded()),
                          timescale: Self.timescale)
        if let last = lastTime, time <= last { return nil }
        lastTime = time
        return time
    }

    /// Average achieved frame rate over a capture: (frameCount - 1)
    /// intervals across the first→last timestamp span, rounded. Falls back
    /// to 30 (the AVCaptureDepthDataOutput hardware ceiling) when there
    /// aren't two distinct timestamps to measure.
    static func measuredFPS(frameCount: Int, firstSeconds: Double, lastSeconds: Double) -> Int {
        let span = lastSeconds - firstSeconds
        guard frameCount >= 2, span > 0 else { return 30 }
        return max(1, Int((Double(frameCount - 1) / span).rounded()))
    }
}
