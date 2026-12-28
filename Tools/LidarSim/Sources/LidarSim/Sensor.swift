// Turns exact distances into what DeepSi receives from an iPhone.
//
// Compared with real DeepSi recordings (docs/screenshot-fixtures), a streamed LiDAR depth map is:
//   * 320 x 240 pixels, nothing finer;
//   * very smooth inside an object: about 576 laser dots are spread over the frame and the rest is filled in,
//     so folds, eyes and fur melt away;
//   * crisp but ragged at an object's outline, which follows the colour camera, a pixel or two off;
//   * free of speckle and of holes;
//   * disparity (1 / metres), so everything nearer than a metre is full strength and the far wall is nearly dark.
import Foundation

struct DepthMap {
    let width: Int, height: Int
    var metres: [Double]
    subscript(x: Int, y: Int) -> Double {
        get { metres[min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)] }
        set { metres[y * width + x] = newValue }
    }
}

enum Sensor {
    static let farthest = 9.0

    /// Exact distance along the optical axis for every pixel of a portrait frame.
    static func render(_ scene: Scene, width: Int, height: Int) -> DepthMap {
        var map = DepthMap(width: width, height: height, metres: Array(repeating: farthest, count: width * height))
        let cam = scene.camera
        let focal = Double(height) / 2 / tan(cam.longFOV / 2)
        map.metres.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let base = out.baseAddress!
            DispatchQueue.concurrentPerform(iterations: height) { y in
                for x in 0..<width {
                    var ray = normalize(V3((Double(x) + 0.5 - Double(width) / 2) / focal, -(Double(y) + 0.5 - Double(height) / 2) / focal, 1))
                    let axis = ray.z
                    ray = rotY(rotX(ray, cam.pitch), cam.yaw)
                    var t = 0.12
                    for _ in 0..<220 {
                        let d = scene.distance(cam.position + ray * t)
                        if d < 0.0008 * t || t > farthest { break }
                        t += d * 0.92
                    }
                    base[y * width + x] = min(t * axis, farthest)
                }
            }
        }
        return map
    }

    /// The sensor's look, from the exact map.
    static func stream(_ exact: DepthMap, seed: UInt64, frontCamera: Bool) -> DepthMap {
        // The front TrueDepth camera projects some thirty thousand dots: a face keeps its features.
        let ragged1 = frontCamera ? 1.2 : 2.0
        let w = exact.width, h = exact.height
        let n1 = Noise(seed: seed), n2 = Noise(seed: seed &+ 77)
        // 1. Ragged outlines: look each pixel up a little beside where it should be, in small blocks.
        var ragged = exact
        for y in 0..<h {
            for x in 0..<w {
                let bx = Double(x / 2), by = Double(y / 2)
                let dx = (n1(bx / 2.6, by / 2.6) - 0.5) * ragged1 + (n1(bx / 8, by / 8, 3) - 0.5) * 4.0
                let dy = (n2(bx / 2.6, by / 2.6) - 0.5) * ragged1 + (n2(bx / 8, by / 8, 3) - 0.5) * 4.0
                ragged[x, y] = exact[x + Int(dx.rounded()), y + Int(dy.rounded())]
            }
        }
        // 2. Fill-in from sparse dots: smooth within a surface, never across an outline.
        var smooth = ragged
        for (radius, pass) in frontCamera ? [(2, 2)] : [(5, 0), (4, 1), (2, 2)] {
            let source = smooth
            smooth.metres.withUnsafeMutableBufferPointer { out in
                nonisolated(unsafe) let base = out.baseAddress!
                DispatchQueue.concurrentPerform(iterations: h) { y in
                    for x in 0..<w {
                        let c = source[x, y]
                        let tolerance = c * (frontCamera ? 0.03 : pass == 2 ? 0.05 : 0.075)
                        var sum = 0.0, weight = 0.0
                        for j in -radius...radius {
                            for i in -radius...radius {
                                let v = source[x + i, y + j]
                                let e = (v - c) / tolerance
                                let k = exp(-e * e - Double(i * i + j * j) / Double(radius * radius))
                                sum += v * k; weight += k
                            }
                        }
                        base[y * w + x] = sum / weight
                    }
                }
            }
        }
        // 3. Slow drift across the frame, like the real map's faint uneven patches.
        for y in 0..<h {
            for x in 0..<w {
                smooth[x, y] *= 1 + (n1(Double(x) / 34, Double(y) / 34, 9) - 0.5) * 0.035
            }
        }
        return smooth
    }

    /// What the app colours, 0...1. Rear: disparity, full strength from a metre in. Front: stretched to the whole range.
    static func disparity(_ map: DepthMap, frontCamera: Bool) -> [Double] {
        let raw = map.metres.map { 1 / $0 }
        guard frontCamera, let lo = raw.min(), let hi = raw.max(), hi > lo else { return raw.map { min($0, 1) } }
        return raw.map { ($0 - lo) / (hi - lo) }
    }
}
