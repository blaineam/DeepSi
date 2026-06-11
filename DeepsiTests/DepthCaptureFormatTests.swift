//
//  DepthCaptureFormatTests.swift
//  DeepsiTests
//
//  Hermetic tests for the depth capture format selection (mocked device
//  format lists — no camera) and the presentation-timestamp math that turns
//  real delivery times into the strictly increasing PTS sequence the
//  VideoWriter requires.
//

import XCTest
import CoreMedia
@testable import Deepsi

final class DepthFormatPickerTests: XCTestCase {

    // MARK: - bestSelection: frame rate dominates

    func testPicksHighestDepthFrameRateAcrossVideoFormats() {
        // Modeled on a real LiDAR device: photo-oriented formats only reach
        // 24 fps depth; the 1920x1440 video format reaches 30.
        let formats = [
            VideoFormatOption(width: 4032, height: 3024, depthOptions: [
                DepthFormatOption(maxFrameRate: 24, width: 320, height: 240),
            ]),
            VideoFormatOption(width: 3840, height: 2880, depthOptions: [
                DepthFormatOption(maxFrameRate: 24, width: 768, height: 576),
            ]),
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
            ]),
        ]
        let selection = DepthFormatPicker.bestSelection(from: formats)
        XCTAssertEqual(selection, DepthFormatPicker.Selection(videoIndex: 2, depthIndex: 0),
                       "30 fps depth must beat 24 fps depth even on a larger depth map")
    }

    func testPicksHighestRateDepthOptionWithinOneVideoFormat() {
        let formats = [
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 15, width: 320, height: 240),
                DepthFormatOption(maxFrameRate: 30, width: 160, height: 120),
            ]),
        ]
        let selection = DepthFormatPicker.bestSelection(from: formats)
        XCTAssertEqual(selection, DepthFormatPicker.Selection(videoIndex: 0, depthIndex: 1))
    }

    // MARK: - bestSelection: tie-breaks

    func testTieBreaksByDepthResolutionThenVideoResolution() {
        // Same 30 fps everywhere: prefer the larger depth map …
        let depthRes = [
            VideoFormatOption(width: 1920, height: 1080, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 180),
            ]),
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
            ]),
        ]
        XCTAssertEqual(DepthFormatPicker.bestSelection(from: depthRes),
                       DepthFormatPicker.Selection(videoIndex: 1, depthIndex: 0))

        // … and with identical depth maps, prefer the larger video frame.
        let videoRes = [
            VideoFormatOption(width: 1280, height: 720, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
            ]),
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
            ]),
        ]
        XCTAssertEqual(DepthFormatPicker.bestSelection(from: videoRes),
                       DepthFormatPicker.Selection(videoIndex: 1, depthIndex: 0))
    }

    func testFirstSelectionWinsOnExactTies() {
        let formats = [
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
                DepthFormatOption(maxFrameRate: 30, width: 320, height: 240),
            ]),
        ]
        XCTAssertEqual(DepthFormatPicker.bestSelection(from: formats),
                       DepthFormatPicker.Selection(videoIndex: 0, depthIndex: 0),
                       "Deterministic: identical candidates resolve to the first")
    }

    // MARK: - bestSelection: degenerate inputs

    func testReturnsNilWhenNoFormats() {
        XCTAssertNil(DepthFormatPicker.bestSelection(from: []))
    }

    func testSkipsVideoFormatsWithoutDepthSupport() {
        let formats = [
            VideoFormatOption(width: 4032, height: 3024, depthOptions: []),
            VideoFormatOption(width: 1920, height: 1440, depthOptions: [
                DepthFormatOption(maxFrameRate: 24, width: 320, height: 240),
            ]),
            VideoFormatOption(width: 3840, height: 2160, depthOptions: []),
        ]
        XCTAssertEqual(DepthFormatPicker.bestSelection(from: formats),
                       DepthFormatPicker.Selection(videoIndex: 1, depthIndex: 0))
    }

    func testReturnsNilWhenNoFormatSupportsDepth() {
        let formats = [
            VideoFormatOption(width: 1920, height: 1080, depthOptions: []),
            VideoFormatOption(width: 3840, height: 2160, depthOptions: []),
        ]
        XCTAssertNil(DepthFormatPicker.bestSelection(from: formats))
    }
}

final class DepthFrameClockTests: XCTestCase {

    // MARK: - Presentation timestamps from real delivery times

    func testPTSSequenceFromSimulatedDeliveryTimes() {
        // A 30 fps delivery stream starting at an arbitrary session clock
        // value (capture timestamps never start at zero).
        var clock = DepthFrameClock()
        let deliveries = (0..<10).map { 1234.5 + Double($0) / 30.0 }
        let ptss = deliveries.compactMap { clock.presentationTime(forDeliveredSeconds: $0) }

        XCTAssertEqual(ptss.count, deliveries.count, "Every advancing delivery yields a PTS")
        for pts in ptss {
            XCTAssertEqual(pts.timescale, DepthFrameClock.timescale)
        }
        // Strictly increasing, and each PTS matches the REAL delivery time
        // to within quantization (1/600 s) — not an assumed 1/60 grid.
        for (index, pts) in ptss.enumerated() {
            if index > 0 {
                XCTAssertLessThan(ptss[index - 1], pts)
            }
            XCTAssertEqual(pts.seconds, deliveries[index], accuracy: 1.0 / 600.0)
        }
    }

    func testIrregularDeliveryKeepsRealSpacing() {
        // Sensor hiccup: a dropped frame leaves a 2x gap — the PTS gap must
        // mirror it so playback shows the pause instead of speeding up.
        var clock = DepthFrameClock()
        let t0 = clock.presentationTime(forDeliveredSeconds: 10.0)!
        let t1 = clock.presentationTime(forDeliveredSeconds: 10.0 + 1.0 / 30.0)!
        let t2 = clock.presentationTime(forDeliveredSeconds: 10.0 + 3.0 / 30.0)!

        let firstGap = (t1 - t0).seconds
        let secondGap = (t2 - t1).seconds
        XCTAssertEqual(firstGap, 1.0 / 30.0, accuracy: 2.0 / 600.0)
        XCTAssertEqual(secondGap, 2.0 / 30.0, accuracy: 2.0 / 600.0)
    }

    func testRejectsDuplicateAndBackwardTimestamps() {
        var clock = DepthFrameClock()
        XCTAssertNotNil(clock.presentationTime(forDeliveredSeconds: 5.0))
        XCTAssertNil(clock.presentationTime(forDeliveredSeconds: 5.0), "Duplicate must be skipped")
        XCTAssertNil(clock.presentationTime(forDeliveredSeconds: 4.9), "Backward must be skipped")
        XCTAssertNotNil(clock.presentationTime(forDeliveredSeconds: 5.1), "Time moves on")
    }

    func testSubQuantumDeliveriesCollapse() {
        // Two deliveries inside the same 1/600 s tick can't both advance the
        // clock — the writer requires strictly increasing PTS.
        var clock = DepthFrameClock()
        XCTAssertNotNil(clock.presentationTime(forDeliveredSeconds: 1.0))
        XCTAssertNil(clock.presentationTime(forDeliveredSeconds: 1.0 + 0.0001))
    }

    // MARK: - Measured fps

    func testMeasuredFPSForThirtyFPSCapture() {
        // 31 frames spanning exactly 1 second = 30 intervals/second.
        XCTAssertEqual(DepthFrameClock.measuredFPS(frameCount: 31, firstSeconds: 100.0, lastSeconds: 101.0), 30)
    }

    func testMeasuredFPSRoundsToNearest() {
        // 23 intervals over 1.02 s ≈ 22.5 → rounds to 23 (banker's-free .rounded()).
        let fps = DepthFrameClock.measuredFPS(frameCount: 24, firstSeconds: 0, lastSeconds: 1.02)
        XCTAssertEqual(fps, 23)
    }

    func testMeasuredFPSFallsBackTo30WithoutTwoFrames() {
        XCTAssertEqual(DepthFrameClock.measuredFPS(frameCount: 0, firstSeconds: 0, lastSeconds: 0), 30)
        XCTAssertEqual(DepthFrameClock.measuredFPS(frameCount: 1, firstSeconds: 5, lastSeconds: 5), 30)
        XCTAssertEqual(DepthFrameClock.measuredFPS(frameCount: 5, firstSeconds: 5, lastSeconds: 5), 30,
                       "Zero span can't be measured")
    }

    func testMeasuredFPSNeverBelowOne() {
        XCTAssertEqual(DepthFrameClock.measuredFPS(frameCount: 2, firstSeconds: 0, lastSeconds: 100), 1)
    }
}
