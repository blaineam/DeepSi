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
        if documents {
            return self.getDocumentsDirectory().appendingPathComponent("DEEPSI-" + name + "-" + timestamp + "." + ext)
        }
        return self.getTemporaryDirectory().appendingPathComponent("DEEPSI-" + name + "-" + timestamp + "." + ext)
    }
    
    private func getDocumentsDirectory() -> URL {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        return paths[0]
    }
    
    private func getTemporaryDirectory() -> URL {
        return FileManager.default.temporaryDirectory
    }
}
