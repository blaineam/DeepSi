import Photos
import UIKit

/// The slice of PHPhotoLibrary that PhotoManager needs. Production uses
/// `SystemPhotoLibrary` (a thin pass-through to PhotoKit); tests inject a
/// fake so the find-or-create-album → add-asset flow is exercised without
/// touching the real library or a TCC prompt.
protocol PhotoLibraryClient {
    func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void)
    func fetchAlbum(named name: String) -> PHAssetCollection?
    func createAlbum(named name: String, completion: @escaping (Bool, Error?) -> Void)
    func addImage(_ image: UIImage, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void)
    func addVideo(at url: URL, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void)
}

struct SystemPhotoLibrary: PhotoLibraryClient {
    func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void) {
        PHPhotoLibrary.requestAuthorization(handler)
    }

    func fetchAlbum(named name: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", name)
        let collection = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options)
        return collection.firstObject ?? nil
    }

    func createAlbum(named name: String, completion: @escaping (Bool, Error?) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
        }, completionHandler: completion)
    }

    func addImage(_ image: UIImage, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            let assetChangeRequest = PHAssetChangeRequest.creationRequestForAsset(from: image)
            if let album, let placeholder = assetChangeRequest.placeholderForCreatedAsset {
                let albumChangeRequest = PHAssetCollectionChangeRequest(for: album)
                let enumeration = NSArray(object: placeholder)
                albumChangeRequest?.addAssets(enumeration)
            }
        }, completionHandler: completion)
    }

    func addVideo(at url: URL, to album: PHAssetCollection?, completion: @escaping (Bool, Error?) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            let assetChangeRequest = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            if let album, let placeholder = assetChangeRequest?.placeholderForCreatedAsset {
                let albumChangeRequest = PHAssetCollectionChangeRequest(for: album)
                let enumeration = NSArray(object: placeholder)
                albumChangeRequest?.addAssets(enumeration)
            }
        }, completionHandler: completion)
    }
}

class PhotoManager {
    private var albumName: String
    private var album: PHAssetCollection?
    private let library: PhotoLibraryClient

    init(albumName: String, library: PhotoLibraryClient = SystemPhotoLibrary()) {
        self.albumName = albumName
        self.library = library

        if let album = getAlbum() {
            self.album = album
            return
        }
    }

    private func getAlbum() -> PHAssetCollection? {
        library.fetchAlbum(named: albumName)
    }

    private func createAlbum(completion: @escaping (Bool, Error?) -> ()) {
        library.createAlbum(named: self.albumName) { (result, error) in
            if let error = error {
                #if DEBUG
                print("error: \(error.localizedDescription)")
                #endif
                completion(false, error)
            } else {
                self.album = self.getAlbum()
                completion(result, nil)
            }
        }
    }

    private func add(image: UIImage, completion: @escaping (Bool, Error?) -> ()) {
        library.addImage(image, to: self.album, completion: completion)
    }

    private func add(url: URL, completion: @escaping (Bool, Error?) -> ()) {
        library.addVideo(at: url, to: self.album, completion: completion)
    }

    func save(_ image: UIImage, completion: @escaping (Bool, Error?) -> ()) {
        library.requestAuthorization { status in
            guard status == .authorized else {
                // Report the failure — previously the completion was never
                // called here, so callers waited forever.
                completion(false, nil)
                return
            }

            if let _ = self.album {
                self.add(image: image) { (result, error) in
                    completion(result, error)
                }
                return
            }

            self.createAlbum(completion: { _, createError in
                if let createError {
                    // Album creation failed: report it instead of silently
                    // dropping the completion.
                    completion(false, createError)
                    return
                }
                self.add(image: image) { (result, error) in
                    completion(result, error)
                }
            })
        }
    }

    func save(_ url: URL, completion: @escaping (Bool, Error?) -> ()) {
        library.requestAuthorization { status in
            guard status == .authorized else {
                // Report the failure — previously the completion was never
                // called here, so callers waited forever.
                completion(false, nil)
                return
            }

            if let _ = self.album {
                self.add(url: url) { (result, error) in
                    completion(result, error)
                }
                return
            }

            self.createAlbum(completion: { _, createError in
                if let createError {
                    // Album creation failed: report it instead of silently
                    // dropping the completion.
                    completion(false, createError)
                    return
                }
                self.add(url: url) { (result, error) in
                    completion(result, error)
                }
            })
        }
    }
}
