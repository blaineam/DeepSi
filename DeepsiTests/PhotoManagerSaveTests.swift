//
//  PhotoManagerSaveTests.swift
//  DeepsiTests
//
//  Drives PhotoManager's real find-or-create-album -> add-asset flow
//  through a fake PhotoLibraryClient (no PhotoKit, no TCC prompt).
//

import XCTest
import Photos
@testable import Deepsi

final class FakePhotoLibrary: PhotoLibraryClient {
    enum Call: Equatable {
        case auth
        case fetch(String)
        case create(String)
        case addImage(albumTitle: String?)
        case addVideo(URL, albumTitle: String?)
    }

    var status: PHAuthorizationStatus = .authorized
    /// Album returned by fetchAlbum; nil = "album does not exist yet".
    var existingAlbum: PHAssetCollection?
    /// Album that a successful createAlbum makes visible to later fetches.
    var albumAfterCreate: PHAssetCollection?
    var createResult: (Bool, Error?) = (true, nil)
    var addResult: (Bool, Error?) = (true, nil)
    private(set) var calls: [Call] = []
    private(set) var addedImages: [UIImage] = []

    func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void) {
        calls.append(.auth)
        handler(status)
    }

    func fetchAlbum(named name: String) -> PHAssetCollection? {
        calls.append(.fetch(name))
        return existingAlbum
    }

    func createAlbum(named name: String, completion: @escaping (Bool, Error?) -> Void) {
        calls.append(.create(name))
        if createResult.1 == nil {
            existingAlbum = albumAfterCreate
        }
        completion(createResult.0, createResult.1)
    }

    func addImage(_ image: UIImage, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        calls.append(.addImage(albumTitle: album?.localizedTitle))
        addedImages.append(image)
        completion(addResult.0, addResult.1)
    }

    func addVideo(at url: URL, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        calls.append(.addVideo(url, albumTitle: album?.localizedTitle))
        completion(addResult.0, addResult.1)
    }
}

final class PhotoManagerSaveTests: XCTestCase {

    private func album(_ title: String) -> PHAssetCollection {
        PHAssetCollection.transientAssetCollection(with: [], title: title)
    }

    private func image() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    /// Runs a save and returns the completion's arguments, or nil when the
    /// completion was never called (the fake is synchronous, so a missing
    /// call means it will never come).
    private func saveImage(_ manager: PhotoManager, _ img: UIImage) -> (Bool, Error?)? {
        var result: (Bool, Error?)?
        manager.save(img) { saved, error in result = (saved, error) }
        return result
    }

    private func saveVideo(_ manager: PhotoManager, _ url: URL) -> (Bool, Error?)? {
        var result: (Bool, Error?)?
        manager.save(url) { saved, error in result = (saved, error) }
        return result
    }

    func testInitLooksUpTheNamedAlbum() {
        let lib = FakePhotoLibrary()
        _ = PhotoManager(albumName: "DeepSi", library: lib)
        XCTAssertEqual(lib.calls, [.fetch("DeepSi")])
    }

    func testExistingAlbum_imageIsAddedToItWithoutCreatingOne() {
        let lib = FakePhotoLibrary()
        lib.existingAlbum = album("DeepSi")
        let manager = PhotoManager(albumName: "DeepSi", library: lib)
        let img = image()

        let result = saveImage(manager, img)

        XCTAssertEqual(result?.0, true)
        XCTAssertNil(result?.1)
        XCTAssertEqual(lib.calls, [.fetch("DeepSi"), .auth, .addImage(albumTitle: "DeepSi")])
        XCTAssertTrue(lib.addedImages.first === img, "the exact captured image must be saved")
    }

    func testMissingAlbum_isCreatedThenImageAddedIntoTheNewAlbum() {
        let lib = FakePhotoLibrary()
        lib.albumAfterCreate = album("DeepSi")
        let manager = PhotoManager(albumName: "DeepSi", library: lib)

        let result = saveImage(manager, image())

        XCTAssertEqual(result?.0, true)
        XCTAssertEqual(lib.calls, [
            .fetch("DeepSi"), .auth, .create("DeepSi"), .fetch("DeepSi"),
            .addImage(albumTitle: "DeepSi"),
        ])
    }

    func testAlbumIsCreatedOnlyOnce_acrossSaves() {
        let lib = FakePhotoLibrary()
        lib.albumAfterCreate = album("DeepSi")
        let manager = PhotoManager(albumName: "DeepSi", library: lib)

        XCTAssertEqual(saveImage(manager, image())?.0, true)
        XCTAssertEqual(saveImage(manager, image())?.0, true)

        XCTAssertEqual(lib.calls.filter { if case .create = $0 { return true } else { return false } }.count, 1)
    }

    func testVideo_existingAlbum_isAddedToIt() {
        let lib = FakePhotoLibrary()
        lib.existingAlbum = album("DeepSi")
        let manager = PhotoManager(albumName: "DeepSi", library: lib)
        let url = URL(fileURLWithPath: "/tmp/DEEPSI-Video.mp4")

        let result = saveVideo(manager, url)

        XCTAssertEqual(result?.0, true)
        XCTAssertEqual(lib.calls.last, .addVideo(url, albumTitle: "DeepSi"))
    }

    func testVideo_missingAlbum_isCreatedThenAdded() {
        let lib = FakePhotoLibrary()
        lib.albumAfterCreate = album("DeepSi")
        let manager = PhotoManager(albumName: "DeepSi", library: lib)
        let url = URL(fileURLWithPath: "/tmp/DEEPSI-Video.mp4")

        let result = saveVideo(manager, url)

        XCTAssertEqual(result?.0, true)
        XCTAssertEqual(lib.calls, [
            .fetch("DeepSi"), .auth, .create("DeepSi"), .fetch("DeepSi"),
            .addVideo(url, albumTitle: "DeepSi"),
        ])
    }

    func testAddFailure_propagatesFalseAndTheError() {
        let lib = FakePhotoLibrary()
        lib.existingAlbum = album("DeepSi")
        let failure = NSError(domain: "PHPhotosErrorDomain", code: 3311)
        lib.addResult = (false, failure)
        let manager = PhotoManager(albumName: "DeepSi", library: lib)

        let imageResult = saveImage(manager, image())
        XCTAssertEqual(imageResult?.0, false)
        XCTAssertEqual((imageResult?.1 as NSError?)?.code, 3311)

        let videoResult = saveVideo(manager, URL(fileURLWithPath: "/tmp/v.mp4"))
        XCTAssertEqual(videoResult?.0, false)
        XCTAssertEqual((videoResult?.1 as NSError?)?.code, 3311)
    }

    func testDeniedAuthorization_completesWithFalse_andTouchesNothing() {
        for status in [PHAuthorizationStatus.denied, .restricted, .notDetermined] {
            let lib = FakePhotoLibrary()
            lib.status = status
            lib.existingAlbum = album("DeepSi")
            let manager = PhotoManager(albumName: "DeepSi", library: lib)

            let imageResult = saveImage(manager, image())
            let videoResult = saveVideo(manager, URL(fileURLWithPath: "/tmp/v.mp4"))

            XCTAssertEqual(imageResult?.0, false, "status \(status.rawValue): image completion must fire with false")
            XCTAssertEqual(videoResult?.0, false, "status \(status.rawValue): video completion must fire with false")
            XCTAssertEqual(lib.calls, [.fetch("DeepSi"), .auth, .auth], "nothing may be written without authorization")
        }
    }

    func testCreateAlbumError_completesWithFalseAndTheError_andAddsNothing() {
        let lib = FakePhotoLibrary()
        lib.createResult = (false, NSError(domain: "PHPhotosErrorDomain", code: 3300))
        let manager = PhotoManager(albumName: "DeepSi", library: lib)

        let imageResult = saveImage(manager, image())
        let videoResult = saveVideo(manager, URL(fileURLWithPath: "/tmp/v.mp4"))

        XCTAssertEqual(imageResult?.0, false)
        XCTAssertEqual((imageResult?.1 as NSError?)?.code, 3300)
        XCTAssertEqual(videoResult?.0, false)
        XCTAssertEqual((videoResult?.1 as NSError?)?.code, 3300)
        XCTAssertTrue(lib.addedImages.isEmpty)
        XCTAssertFalse(lib.calls.contains { if case .addVideo = $0 { return true } else { return false } })
    }
}
