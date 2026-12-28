// swift run -c release LidarSim <output folder> [scene ...]
//
// Draws the simulated scans as 240 x 320 grey PNGs (white = near), the size an iPhone streams when held upright.
// DeepSi colours them through its own pipeline: looks picker, pack cards, screenshot mode.
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard let folder = arguments.first else {
    print("usage: LidarSim <output folder> [scene ...]"); exit(2)
}
let wanted = Set(arguments.dropFirst())
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

for (index, scene) in Scenes.all.enumerated() where wanted.isEmpty || wanted.contains(scene.name) {
    let exact = Sensor.render(scene, width: 240, height: 320)
    let scan = Sensor.stream(exact, seed: UInt64(index + 1) &* 7919, frontCamera: scene.frontCamera)
    let grey = Sensor.disparity(scan, frontCamera: scene.frontCamera).map { UInt8((min(max($0, 0), 1) * 255).rounded()) }
    let url = URL(fileURLWithPath: folder).appendingPathComponent("sim-\(scene.name).png")
    try GreyPNG.encode(grey, width: 240, height: 320).write(to: url)
    print("\(scene.name): \(url.path)")
}
