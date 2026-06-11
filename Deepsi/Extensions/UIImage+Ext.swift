//
//  UIImage+Ext.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import UIKit

extension UIImage {
    func withColor(_ color: UIColor) -> UIImage? {
        UIGraphicsBeginImageContextWithOptions(size, false, scale)
        let drawRect = CGRect(x: 0,y: 0,width: size.width,height: size.height)
        color.setFill()
        UIRectFill(drawRect)
        draw(in: drawRect, blendMode: .screen , alpha: 1)
        let tintedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return tintedImage!
    }

    convenience init?(size: CGSize, colorsArr: [CGColor?]) {
        UIGraphicsBeginImageContextWithOptions(size, false, 0)

        guard let context = UIGraphicsGetCurrentContext() else { return nil }       // If the size is zero, the context will be nil.
        let colors = colorsArr as CFArray
       let space = CGColorSpaceCreateDeviceRGB()
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil)


        context.drawLinearGradient(gradient!, start: CGPoint.zero, end: CGPoint(x: size.width, y: 0), options: .drawsAfterEndLocation)
        guard let image = UIGraphicsGetImageFromCurrentImageContext()?.cgImage else { return nil }
        self.init(cgImage: image)
        defer { UIGraphicsEndImageContext() }
    }
    
    /// Single shared CIContext for CIImage -> CGImage rendering. CIContext
    /// setup is expensive (Metal device + pipeline state); the live depth
    /// pipeline renders through here once per frame, and re-creating the
    /// context each call was a main contributor to depth capture stalling
    /// at ~22-24 fps. CIContext is documented thread-safe.
    private static let sharedCIContext = CIContext(options: nil)

    func fromCIImage(inputImage: CIImage) -> UIImage? {
        if let cgImage = UIImage.sharedCIContext.createCGImage(inputImage, from: inputImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        return nil
    }
}
