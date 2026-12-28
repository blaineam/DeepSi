//
//  DepthColorizer.swift
//  Deepsi
//
//  The single colorize step shared by the live sensor path
//  (AVDepthData.depthMapTransformedImage) and screenshot mode
//  (ScreenshotMode): a disparity image is mapped through a
//  systemBackground → theme-color gradient via CIColorMap and cropped
//  to the view port. Extracted from AVDepthData+Ext so screenshot mode
//  renders through EXACTLY the same code the sensor stream does.
//

import UIKit
import CoreImage

enum DepthColorizer {

    /// Shared context for the small readbacks below (the per-frame render
    /// path keeps using UIImage.sharedCIContext via fromCIImage).
    private static let context = CIContext(options: nil)

    /// Map a disparity image through the systemBackground → theme gradient
    /// (CIColorMap) and crop to the view port. This is the exact transform
    /// the live depth stream goes through for every frame.
    /// `table` is a look with a ramp of its own (Heat Vision, Dual Tone): it replaces the background → color gradient.
    static func colorize(disparity: CIImage, viewPort: CGRect, colorTheme: UIColor, table: CIImage? = nil) -> UIImage? {
        guard let gradient = table ?? backgroundGradient(to: colorTheme),
              let colorTransform = CIFilter(name: "CIColorMap")
        else { return nil }
        colorTransform.setValue(gradient, forKey: kCIInputGradientImageKey)
        colorTransform.setValue(disparity, forKey: kCIInputImageKey)
        guard let mappedImage = colorTransform.outputImage else { return nil }
        return UIImage().fromCIImage(inputImage: mappedImage.cropped(to: viewPort))
    }

    private static func backgroundGradient(to color: UIColor) -> CIImage? {
        UIImage(size: CGSize(width: 100, height: 50), colorsArr: [UIColor.systemBackground.cgColor, color.cgColor])?
            .cgImage.map { CIImage(cgImage: $0) }
    }

    /// Recover a grayscale disparity proxy from an ALREADY-COLORIZED RGB
    /// depth render (a previous DeepSi capture). The colorize gradient runs
    /// dark background → theme color, so max(R,G,B) is monotone in the
    /// original disparity; the proxy is then range-normalized so it spans
    /// the full gradient when re-colorized in a different theme.
    static func disparityProxy(from image: CIImage) -> CIImage? {
        guard let maxComponent = CIFilter(name: "CIMaximumComponent") else { return nil }
        maxComponent.setValue(image, forKey: kCIInputImageKey)
        guard let gray = maxComponent.outputImage else { return nil }
        return normalized(gray)
    }

    /// Stretch a grayscale image so its min..max spans 0..1 (full gradient).
    static func normalized(_ gray: CIImage) -> CIImage? {
        guard let (minValue, maxValue) = valueRange(of: gray), maxValue > minValue else { return gray }
        let scale = 1.0 / (maxValue - minValue)
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return gray }
        matrix.setValue(gray, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: CGFloat(scale), y: 0, z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0, y: CGFloat(scale), z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: CGFloat(scale), w: 0), forKey: "inputBVector")
        let bias = CGFloat(-minValue * scale)
        matrix.setValue(CIVector(x: bias, y: bias, z: bias, w: 0), forKey: "inputBiasVector")
        return matrix.outputImage
    }

    /// (min, max) of the red channel via CIAreaMinimum/CIAreaMaximum 1x1
    /// readbacks (8-bit precision is plenty for a screenshot still).
    static func valueRange(of image: CIImage) -> (min: Double, max: Double)? {
        func areaValue(_ filterName: String) -> Double? {
            guard let filter = CIFilter(name: filterName) else { return nil }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(cgRect: image.extent), forKey: kCIInputExtentKey)
            guard let output = filter.outputImage else { return nil }
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(output, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: nil)
            return Double(pixel[0]) / 255.0
        }
        guard let minValue = areaValue("CIAreaMinimum"),
              let maxValue = areaValue("CIAreaMaximum") else { return nil }
        return (minValue, maxValue)
    }

    /// Aspect-fill scale (Lanczos) + center-crop an image to the view port,
    /// mirroring how the live render fills the screen.
    static func aspectFill(_ image: CIImage, to viewPort: CGRect) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, viewPort.width > 0, viewPort.height > 0 else { return image }
        let scale = max(viewPort.width / extent.width, viewPort.height / extent.height)
        let scaled: CIImage
        if let lanczos = CIFilter(name: "CILanczosScaleTransform") {
            lanczos.setValue(image, forKey: kCIInputImageKey)
            lanczos.setValue(scale, forKey: kCIInputScaleKey)
            lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)
            scaled = lanczos.outputImage ?? image.transformed(by: .init(scaleX: scale, y: scale))
        } else {
            scaled = image.transformed(by: .init(scaleX: scale, y: scale))
        }
        let scaledExtent = scaled.extent
        let dx = viewPort.minX - scaledExtent.minX - (scaledExtent.width - viewPort.width) / 2
        let dy = viewPort.minY - scaledExtent.minY - (scaledExtent.height - viewPort.height) / 2
        return scaled
            .transformed(by: .init(translationX: dx.rounded(), y: dy.rounded()))
            .cropped(to: viewPort)
    }
}
