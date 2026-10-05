//
//  ShareReadinessTests.swift
//  DeepsiTests
//
//  AssetDetailView's share-button readiness (pure; PHAssets aren't
//  constructible in tests, so the detail UI itself stays device-level).
//

import XCTest
import Photos
@testable import Deepsi

final class ShareReadinessTests: XCTestCase {

    private func ready(_ type: PHAssetMediaType, image: Bool = false, url: URL? = nil, loading: Bool = false) -> Bool {
        AssetDetailView.isMediaReadyForSharing(mediaType: type, imageLoaded: image, videoURL: url, isLoadingVideo: loading)
    }

    func testImageNeedsItsFullImageLoaded() {
        XCTAssertFalse(ready(.image, image: false))
        XCTAssertTrue(ready(.image, image: true))
    }

    func testImageIgnoresVideoState() {
        XCTAssertFalse(ready(.image, image: false, url: URL(fileURLWithPath: "/tmp/v.mp4")))
    }

    func testLoadedVideoIsReady() {
        XCTAssertTrue(ready(.video, url: URL(fileURLWithPath: "/tmp/v.mp4")))
        XCTAssertTrue(ready(.video, url: URL(fileURLWithPath: "/tmp/v.mp4"), loading: true))
    }

    func testVideoStillLoadingIsNotReady() {
        XCTAssertFalse(ready(.video, url: nil, loading: true))
    }

    func testUnloadedVideoNotLoadingIsReady_shareLazilyRetriesTheLoad() {
        // Deliberate: shareAsset() re-requests the AVAsset when no URL is
        // cached, so a failed initial load leaves Share usable as a retry.
        XCTAssertTrue(ready(.video, url: nil, loading: false))
    }

    func testAudioAndUnknownAreNeverShareable() {
        XCTAssertFalse(ready(.audio, image: true, url: URL(fileURLWithPath: "/tmp/a"), loading: false))
        XCTAssertFalse(ready(.unknown, image: true))
    }
}
