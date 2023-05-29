//
//  ARFrame+Ext.swift
//  ExampleOfiOSLiDAR
//
//  Created by TokyoYoshida on 2021/01/14.
//

import UIKit
import AVFoundation

extension AVDepthData {
    func depthMapTransformedImage(orientation: UIInterfaceOrientation, viewPort: CGRect,colorTheme: UIColor, rearCamera: Bool = true) -> UIImage? {
        let pixelBuffer = self.applyingExifOrientation(orientation.exifOrientation(isRearCamera: rearCamera)!).depthDataMap
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let gradientImage = UIImage(size: CGSize(width: 100, height: 50), colorsArr: [UIColor.systemBackground.cgColor, colorTheme.cgColor])
        let colorTransform = CIFilter(name: "CIColorMap")
        colorTransform!.setValue(CIImage(cgImage: gradientImage!.cgImage!), forKey: kCIInputGradientImageKey)
        colorTransform!.setValue(ciImage, forKey: kCIInputImageKey)
        let mappedImage = (colorTransform?.outputImage!)!
        return UIImage().fromCIImage(inputImage: mappedImage.cropped(to: viewPort))
    }
}
