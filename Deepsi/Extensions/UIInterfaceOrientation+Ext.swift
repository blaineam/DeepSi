//
//  UIInterface+Ext.swift
//  Deepsi
//
//  Created by blaine on 5/23/23.
//

import SwiftUI

extension UIInterfaceOrientation {
    func exifOrientation(isRearCamera: Bool = true) -> CGImagePropertyOrientation? {
        if isRearCamera {
            switch self {
                case .portrait: return .right
                case .portraitUpsideDown: return .left
                case .landscapeLeft: return .down
                case .landscapeRight: return .up
                default: return nil
            }
        }
        switch self {
            case .portrait: return .leftMirrored
            case .portraitUpsideDown: return .rightMirrored
            case .landscapeLeft: return .upMirrored
            case .landscapeRight: return .downMirrored
            default: return nil
        }
        
    }
}
