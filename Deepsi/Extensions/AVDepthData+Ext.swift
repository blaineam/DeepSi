//
//  ARFrame+Ext.swift
//  ExampleOfiOSLiDAR
//
//  Created by TokyoYoshida on 2021/01/14.
//

import UIKit
import AVFoundation
import Accelerate

/* Utility functions for dealing with 16-bit floating point values in Swift. */

/**
  Since Swift has no datatype for a 16-bit float we use `UInt16`s instead,
  which take up the same amount of memory. (Note: The simd framework does
  have "half" types but only for 2, 3, or 4-element vectors, not scalars.)
*/
public typealias Float16 = UInt16

/**
  Creates a new array of Swift `Float` values from a buffer of float-16s.
*/
public func float16to32(_ input: UnsafeMutablePointer<Float16>, count: Int) -> [Float] {
  var output = [Float](repeating: 0, count: count)
  float16to32(input: input, output: &output, count: count)
  return output
}

/**
  Converts a buffer of float-16s into a buffer of `Float`s, in-place.
*/
public func float16to32(input: UnsafeMutablePointer<Float16>, output: UnsafeMutableRawPointer, count: Int) {
  var bufferFloat16 = vImage_Buffer(data: input, height: 1, width: UInt(count), rowBytes: count * 2)
  var bufferFloat32 = vImage_Buffer(data: output, height: 1, width: UInt(count), rowBytes: count * 4)

  if vImageConvert_Planar16FtoPlanarF(&bufferFloat16, &bufferFloat32, 0) != kvImageNoError {
    #if DEBUG
    print("Error converting float16 to float32")
    #endif
  }
}

/**
  Creates a new array of float-16 values from a buffer of `Float`s.
*/
public func float32to16(_ input: UnsafeMutablePointer<Float>, count: Int) -> [Float16] {
  var output = [Float16](repeating: 0, count: count)
  float32to16(input: input, output: &output, count: count)
  return output
}

/**
  Converts a buffer of `Float`s into a buffer of float-16s, in-place.
*/
public func float32to16(input: UnsafeMutablePointer<Float>, output: UnsafeMutableRawPointer, count: Int) {
  var bufferFloat32 = vImage_Buffer(data: input, height: 1, width: UInt(count), rowBytes: count * 4)
  var bufferFloat16 = vImage_Buffer(data: output, height: 1, width: UInt(count), rowBytes: count * 2)

  if vImageConvert_PlanarFtoPlanar16F(&bufferFloat32, &bufferFloat16, 0) != kvImageNoError {
    #if DEBUG
    print("Error converting float32 to float16")
    #endif
  }
}

extension CVPixelBuffer {
   func vectorNormalize( targetVector: [Float]) -> [Float] {
         let maxValue = vDSP.maximum(targetVector)
         let minValue = vDSP.minimum(targetVector)
         let subtractVector = vDSP.add(-minValue, targetVector)
         // A flat map (max == min, e.g. a covered front camera) has no
         // range to stretch: dividing by zero filled it with NaN. Every
         // value equals the minimum, so it normalizes to 0.
         guard maxValue > minValue else { return subtractVector }

         let result = vDSP.divide(subtractVector, maxValue - minValue)
        return result
     }

     func normalize() {
         CVPixelBufferLockBaseAddress(self,
                                      CVPixelBufferLockFlags(rawValue: 0))
         let width = CVPixelBufferGetWidth(self)
         let height = CVPixelBufferGetHeight(self)
         let count = width * height
         
         if count == 0 {
             return
         }

         guard let pixelBufferBase = CVPixelBufferGetBaseAddress(self)?.assumingMemoryBound(to: Float16.self) else {
             return
         }
         var normalizedDisparity = vectorNormalize(targetVector: float16to32(pixelBufferBase, count: count))

         pixelBufferBase.initialize(from: float32to16(&normalizedDisparity, count: count), count: count)

         CVPixelBufferUnlockBaseAddress(self, CVPixelBufferLockFlags(rawValue: 0))
     }

}

extension AVDepthData {
    func depthMapTransformedImage(orientation: UIInterfaceOrientation, viewPort: CGRect, colorTheme: UIColor, table: CIImage? = nil, rearCamera: Bool = true) -> UIImage? {
        var avdepthdata = self.applyingExifOrientation(orientation.exifOrientation(isRearCamera: rearCamera)!)
        if avdepthdata.depthDataType != kCVPixelFormatType_DisparityFloat16 {
            avdepthdata = avdepthdata.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat16)
        }
        let pixelBuffer = avdepthdata.depthDataMap
        if (!rearCamera) {
            pixelBuffer.normalize()
        }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer )
        // Single colorize step shared with screenshot mode (DepthColorizer):
        // systemBackground → theme gradient through CIColorMap, cropped to
        // the view port. Behavior-identical to the previous inline code.
        return DepthColorizer.colorize(disparity: ciImage, viewPort: viewPort, colorTheme: colorTheme, table: table)
    }
}
