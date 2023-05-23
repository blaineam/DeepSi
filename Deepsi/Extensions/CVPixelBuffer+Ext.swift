import Accelerate
import AVFoundation

extension CVPixelBuffer {
    func normalize() {
        CVPixelBufferLockBaseAddress(self, CVPixelBufferLockFlags(rawValue: 0))
        
        let width = CVPixelBufferGetWidthOfPlane(self, 0)
        let height = CVPixelBufferGetHeightOfPlane(self, 0)
        let count = width * height

        let pixelBufferBase = unsafeBitCast(CVPixelBufferGetBaseAddressOfPlane(self, 0), to: UnsafeMutablePointer<Float>.self)
        let depthCopyBuffer = UnsafeMutableBufferPointer<Float>(start: pixelBufferBase, count: count)

        let maxValue = vDSP.maximum(depthCopyBuffer)
        let minValue = vDSP.minimum(depthCopyBuffer)
        let range = maxValue - minValue
        let negMinValue = -minValue

        let subtractVector = vDSP.add(negMinValue, depthCopyBuffer)
        let normalizedDisparity = vDSP.divide(subtractVector, range)
        pixelBufferBase.initialize(from: normalizedDisparity, count: count)

        CVPixelBufferUnlockBaseAddress(self, CVPixelBufferLockFlags(rawValue: 0))
    }
}
