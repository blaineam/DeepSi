//
//  FileNamer.swift
//  Deepsi
//
//  Created by blaine on 5/22/23.
//

import Foundation

class FileNamer {
    public func new(name: String, ext: String, documents: Bool = false) -> URL {
        let timestamp = Date().ISO8601Format().replacingOccurrences(of: ":", with: "-")
        let directory = documents ? self.getDocumentsDirectory() : self.getTemporaryDirectory()
        let base = "DEEPSI-" + name + "-" + timestamp
        // The timestamp only has 1-second resolution: a second file in the
        // same second used to get the SAME path, and AVAssetWriter refuses to
        // overwrite ("Cannot Save"), failing the second video. Disambiguate
        // with a counter when the path is already taken.
        var url = directory.appendingPathComponent(base + "." + ext)
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent(base + "-\(counter)." + ext)
            counter += 1
        }
        return url
    }
    
    private func getDocumentsDirectory() -> URL {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        return paths[0]
    }
    
    private func getTemporaryDirectory() -> URL {
        return FileManager.default.temporaryDirectory
    }
}
