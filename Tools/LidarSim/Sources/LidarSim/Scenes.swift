// The scenes. Everything here is invented: nobody was scanned to make them.
import Foundation

struct Camera {
    var position: V3
    /// Radians; positive looks down.
    var pitch: Double
    var yaw: Double = 0
    /// Field of view along the LONG side of the frame. The rear LiDAR camera streams about 68 degrees.
    var longFOV: Double = 68 * .pi / 180
}

struct Scene {
    let name: String
    let camera: Camera
    let distance: (V3) -> Double
    /// Front TrueDepth captures are stretched to the full range by the app, rear ones are not.
    var frontCamera = false
}

enum Scenes {
    static let bumps = Noise(seed: 0x5EED)

    // MARK: Rooms

    static func room(_ p: V3, back: Double, left: Double, right: Double) -> Double {
        var d = p.y
        d = min(d, back - p.z)
        d = min(d, p.x + left)
        d = min(d, right - p.x)
        return min(d, 2.6 - p.y)
    }

    static func sofa(_ p: V3, _ c: V3) -> Double {
        let q = p - c
        var d = roundBox(q, V3(0, 0.22, 0), V3(0.92, 0.20, 0.42), 0.05)
        d = blend(d, roundBox(q, V3(0, 0.58, 0.34), V3(0.90, 0.30, 0.12), 0.08), 0.03)
        d = blend(d, roundBox(q, V3(-0.92, 0.36, 0), V3(0.12, 0.30, 0.44), 0.09), 0.03)
        d = blend(d, roundBox(q, V3(0.92, 0.36, 0), V3(0.12, 0.30, 0.44), 0.09), 0.03)
        d = min(d, roundBox(q, V3(-0.40, 0.47, -0.04), V3(0.40, 0.08, 0.40), 0.07))
        d = min(d, roundBox(q, V3(0.40, 0.47, -0.04), V3(0.40, 0.08, 0.40), 0.07))
        let c1 = rotZ(rotX(q - V3(-0.55, 0.70, 0.12), 0.25), 0.3)
        return min(d, roundBox(c1, .zero, V3(0.20, 0.20, 0.07), 0.07))
    }

    static func floorLamp(_ p: V3, _ c: V3) -> Double {
        let q = p - c
        var d = cone(q, .zero, 0.03, 0.15, 0.14)
        d = min(d, cone(q, .zero, 1.35, 0.016, 0.016))
        return min(d, cone(q, V3(0, 1.28, 0), 0.30, 0.21, 0.13))
    }

    static func pottedPlant(_ p: V3, _ c: V3, scale s: Double) -> Double {
        let q = (p - c) / s
        var d = cone(q, .zero, 0.34, 0.13, 0.18)
        for i in 0..<9 {
            let a = Double(i) * 2.399, lift = 0.55 + 0.34 * Double((i * 5) % 9) / 9
            let r = 0.24 + 0.10 * Double((i * 7) % 5) / 5
            let tip = V3(cos(a) * r, lift + 0.12, sin(a) * r)
            d = min(d, limb(q, V3(0, 0.3, 0), tip * V3(0.8, 0.9, 0.8), 0.012, 0.008))
            var l = rotY(q - tip, a)
            l = rotZ(l, 0.55 + 0.25 * sin(Double(i) * 1.7))
            d = min(d, ellipsoid(l, .zero, V3(0.19, 0.022, 0.105)) * 0.7)
        }
        return d * s
    }

    static func pictureWall(_ p: V3, back: Double) -> Double {
        min(roundBox(p, V3(-0.62, 1.72, back - 0.02), V3(0.25, 0.32, 0.035), 0.01),
            roundBox(p, V3(0.02, 1.86, back - 0.02), V3(0.22, 0.17, 0.035), 0.01))
    }

    // MARK: Creatures

    /// A dog sitting, facing the camera (towards -z). Origin on the floor under the chest.
    static func dog(_ p: V3, tilt: Double) -> Double {
        // Body: upright chest into a rounded rear.
        var d = limb(p, V3(0, 0.40, 0.03), V3(0, 0.17, 0.24), 0.118, 0.150)
        d = blend(d, ellipsoid(p, V3(0, 0.36, -0.03), V3(0.115, 0.15, 0.10)), 0.06)
        // Haunches and hind paws.
        for s in [-1.0, 1.0] {
            d = blend(d, ellipsoid(p, V3(s * 0.135, 0.135, 0.17), V3(0.075, 0.125, 0.14)), 0.05)
            d = blend(d, limb(p, V3(s * 0.165, 0.035, 0.10), V3(s * 0.175, 0.03, -0.03), 0.036, 0.034), 0.03)
            // Front legs.
            d = blend(d, limb(p, V3(s * 0.070, 0.32, -0.05), V3(s * 0.066, 0.05, -0.08), 0.046, 0.032), 0.04)
            d = blend(d, ellipsoid(p, V3(s * 0.066, 0.028, -0.105), V3(0.036, 0.028, 0.052)), 0.02)
        }
        // Neck.
        d = blend(d, limb(p, V3(0, 0.45, 0.0), V3(0, 0.575, -0.045), 0.095, 0.080), 0.05)
        // Head, tilted the way dogs do.
        let h = rotZ(rotX(p - V3(0, 0.635, -0.075), -0.10), tilt)
        var head = ellipsoid(h, .zero, V3(0.092, 0.086, 0.100))
        head = blend(head, limb(h, V3(0, -0.018, -0.060), V3(0, -0.034, -0.150), 0.050, 0.036), 0.035)
        head = blend(head, sphere(h, V3(0, -0.018, -0.178), 0.018), 0.012)
        for s in [-1.0, 1.0] {
            head = blend(head, sphere(h, V3(s * 0.036, 0.030, -0.074), 0.026), 0.03)
            let e = rotZ(h - V3(s * 0.098, 0.012, 0.005), s * 0.22)
            head = blend(head, ellipsoid(e, V3(0, -0.030, 0), V3(0.024, 0.078, 0.046)), 0.022)
        }
        d = blend(d, head, 0.03)
        // Tail curling round.
        d = blend(d, limb(p, V3(0.10, 0.06, 0.34), V3(0.31, 0.045, 0.25), 0.036, 0.024), 0.03)
        return blend(d, limb(p, V3(0.31, 0.045, 0.25), V3(0.37, 0.05, 0.10), 0.024, 0.014), 0.02)
    }

    /// Hand with the palm facing -z, fingers up. Origin at the wrist.
    /// Seen from the front, palm to you, a RIGHT hand has its thumb on your right (+x) and a left hand on your left.
    enum Side { case left, right }

    static func hand(_ p: V3, _ side: Side, spread: Double, thumb: Double = 1) -> Double {
        // Drawn as a left hand, thumb on -x; a right hand is its mirror image.
        let q = V3(side == .left ? p.x : -p.x, p.y, p.z)
        // Palm: narrower at the wrist, widest under the fingers.
        var d = limb(q, V3(-0.008, 0.012, 0), V3(-0.018, 0.082, 0), 0.026, 0.022)
        d = blend(d, limb(q, V3(0.010, 0.012, 0), V3(0.020, 0.080, 0), 0.026, 0.021), 0.02)
        d = blend(d, limb(q, V3(-0.030, 0.090, 0), V3(0.029, 0.084, 0), 0.013, 0.012), 0.015)
        // The pad at the base of the thumb.
        d = blend(d, ellipsoid(q, V3(-0.024, 0.036, -0.010), V3(0.022, 0.034, 0.018)), 0.02)
        // Index, middle, ring, little: root x, root y, length, thickness.
        let fingers: [(Double, Double, Double, Double)] = [(-0.0300, 0.092, 0.074, 0.0108), (-0.0095, 0.097, 0.083, 0.0112),
                                                           (0.0110, 0.094, 0.076, 0.0106), (0.0300, 0.085, 0.060, 0.0094)]
        for (i, f) in fingers.enumerated() {
            let a = (Double(i) - 1.4) * spread
            let mid = V3(f.0 + sin(a) * f.2 * 0.55, f.1 + cos(a) * f.2 * 0.55, -0.004)
            let tip = V3(f.0 + sin(a) * f.2, f.1 + cos(a) * f.2, -0.012)
            d = blend(d, limb(q, V3(f.0, f.1 - 0.012, 0), mid, f.3, f.3 * 0.96), 0.007)
            d = min(d, limb(q, mid, tip, f.3 * 0.96, f.3 * 0.86))
        }
        // Thumb: out from the base of the palm, then up alongside it, ending about level with the index finger's root.
        // `thumb` is how far it is held away from the palm: 1 is an open wave, 0 lies along it.
        let knuckle = V3(-0.046 - 0.020 * thumb, 0.062 - 0.006 * thumb, -0.012)
        let tip = V3(-0.050 - 0.047 * thumb, 0.100 - 0.010 * thumb, -0.016)
        d = blend(d, limb(q, V3(-0.028, 0.024, -0.006), knuckle, 0.0165, 0.0125), 0.014)
        return min(d, limb(q, knuckle, tip, 0.0125, 0.0100))
    }

    struct Pose {
        var rightElbow = V3(-0.36, 1.10, 0.02), rightWrist = V3(-0.40, 1.36, -0.12)
        var rightHand: (tilt: Double, scale: Double) = (0.15, 1)
        var leftElbow = V3(0.32, 1.06, 0.03), leftWrist = V3(0.27, 0.86, -0.12)
        var spread = 0.17
    }

    static func mixed(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }

    /// Someone standing, facing the camera. Origin on the floor between the feet.
    static func person(_ p: V3, _ pose: Pose, hair: Bool = true) -> Double {
        // Loose trousers and shoes.
        var d = 10.0
        for s in [-1.0, 1.0] {
            var leg = limb(p, V3(s * 0.100, 0.92, 0.01), V3(s * 0.120, 0.50, 0), 0.112, 0.092)
            leg = blend(leg, limb(p, V3(s * 0.120, 0.50, 0), V3(s * 0.130, 0.10, 0.02), 0.092, 0.080), 0.03)
            leg = min(leg, ellipsoid(p, V3(s * 0.135, 0.045, -0.060), V3(0.055, 0.048, 0.135)))
            d = min(d, leg)
        }
        // A roomy hooded sweatshirt.
        var torso = roundBox(p, V3(0, 1.06, 0.005), V3(0.205, 0.145, 0.130), 0.115)
        torso = blend(torso, ellipsoid(p, V3(0, 1.24, 0), V3(0.205, 0.24, 0.135)), 0.10)
        torso = blend(torso, limb(p, V3(-0.165, 1.385, 0.01), V3(0.165, 1.385, 0.01), 0.075, 0.075), 0.07)
        torso = blend(torso, limb(p, V3(-0.075, 1.462, 0.035), V3(0.075, 1.462, 0.035), 0.062, 0.062), 0.05)
        torso = blend(torso, limb(p, V3(-0.070, 1.455, -0.030), V3(0, 1.405, -0.085), 0.030, 0.026), 0.03)
        torso = blend(torso, limb(p, V3(0.070, 1.455, -0.030), V3(0, 1.405, -0.085), 0.030, 0.026), 0.03)
        d = blend(d, torso, 0.03)
        // Neck and head.
        d = blend(d, limb(p, V3(0, 1.42, 0.01), V3(0, 1.53, 0), 0.056, 0.052), 0.045)
        var head = ellipsoid(p, V3(0, 1.655, 0), V3(0.076, 0.112, 0.094))
        head = blend(head, ellipsoid(p, V3(0, 1.600, -0.018), V3(0.054, 0.060, 0.070)), 0.03)
        head = blend(head, limb(p, V3(0, 1.672, -0.088), V3(0, 1.640, -0.106), 0.009, 0.013), 0.016)
        for s in [-1.0, 1.0] {
            head = blend(head, ellipsoid(p, V3(s * 0.078, 1.648, 0.008), V3(0.010, 0.027, 0.018)), 0.008)
            head = max(head, -sphere(p, V3(s * 0.031, 1.668, -0.110), 0.026))
        }
        if hair {
            head = blend(head, ellipsoid(p, V3(0.004, 1.704, 0.026), V3(0.098, 0.092, 0.104)), 0.015)
        }
        d = blend(d, head, 0.02)
        // Arms.
        func arm(_ side: Double, _ elbow: V3, _ wrist: V3) -> Double {
            let shoulder = V3(side * 0.190, 1.390, 0.005)
            return blend(limb(p, shoulder, elbow, 0.082, 0.070), limb(p, elbow, mixed(elbow, wrist, 0.86), 0.068, 0.050), 0.04)
        }
        d = blend(d, arm(-1, pose.rightElbow, pose.rightWrist), 0.05)
        d = blend(d, arm(1, pose.leftElbow, pose.leftWrist), 0.05)
        let r = rotZ(p - pose.rightWrist, pose.rightHand.tilt)
        d = blend(d, hand(r / pose.rightHand.scale, .right, spread: pose.spread) * pose.rightHand.scale, 0.02)
        // Hanging relaxed: the back of the hand shows and the thumb is on the side of the body.
        let l = rotY(rotZ(p - pose.leftWrist, .pi - 0.2), .pi)
        return blend(d, hand(l / 1.12, .left, spread: 0.07, thumb: 0.45) * 1.12, 0.012)
    }

    // MARK: Outdoors

    static func tree(_ p: V3, _ c: V3, height h: Double) -> Double {
        let q = p - c
        var d = cone(q, .zero, h * 0.6, 0.13, 0.07)
        for i in 0..<5 {
            let t = Double(i) / 4
            d = min(d, cone(q, V3(0, h * (0.26 + 0.15 * Double(i)), 0), h * 0.27, 0.78 - 0.56 * t, 0.05))
        }
        let ruffle = bumps(q.x * 9, q.y * 9, q.z * 9) * 0.16
        return (d - ruffle) * 0.6
    }

    static func tent(_ p: V3, _ c: V3) -> Double {
        let q = rotY(p - c, 0.35)
        // A ridge tent: two sloping sides, open front.
        let side = (abs(q.x) * 0.80 + q.y * 0.60) - 0.80
        let shell = max(max(abs(side) - 0.02, abs(q.z) - 1.05), -q.y)
        let back = max(max(side, abs(q.z - 1.0) - 0.03), -q.y)
        let ridge = limb(q, V3(0, 1.32, -1.15), V3(0, 1.32, 1.05), 0.02, 0.02)
        return min(min(shell, back), ridge)
    }

    // MARK: The set

    static let all: [Scene] = [
        // 1. The hero: a dog a metre away on the living-room floor.
        Scene(name: "dog", camera: Camera(position: V3(0, 0.86, 0), pitch: 0.24)) { p in
            var d = room(p, back: 3.5, left: 1.9, right: 1.7)
            d = min(d, dog(rotY((p - V3(0.03, 0, 1.36)) / 1.18, 1.02), tilt: 0.0) * 1.18)
            d = min(d, sofa(p, V3(-0.55, 0, 3.0)))
            d = min(d, floorLamp(p, V3(0.78, 0, 2.95)))
            d = min(d, pottedPlant(p, V3(1.05, 0, 2.35), scale: 1.0))
            return min(d, pictureWall(p, back: 3.5))
        },
        // 2. A wave: the hand is nearest, the person behind it, then the room.
        Scene(name: "wave", camera: Camera(position: V3(0, 1.42, 0), pitch: 0.10)) { p in
            var d = room(p, back: 3.3, left: 1.6, right: 1.8)
            var pose = Pose()
            pose.rightElbow = V3(-0.330, 1.12, -0.14); pose.rightWrist = V3(-0.285, 1.36, -0.36)
            pose.rightHand = (0.05, 1.12); pose.spread = 0.18
            d = min(d, person(rotY(p - V3(0.120, 0, 1.30), -0.05), pose))
            d = min(d, pottedPlant(p, V3(-0.86, 0, 2.75), scale: 1.5))
            return min(d, roundBox(p, V3(1.0, 1.0, 3.2), V3(0.42, 1.0, 0.16), 0.02))
        },
        // 3. A quiet room.
        Scene(name: "room", camera: Camera(position: V3(0.05, 1.30, 0), pitch: 0.20)) { p in
            var d = room(p, back: 3.6, left: 1.8, right: 1.6)
            d = min(d, sofa(p, V3(-0.10, 0, 2.85)))
            d = min(d, floorLamp(p, V3(0.62, 0, 2.35)))
            d = min(d, pottedPlant(p, V3(-0.62, 0, 1.75), scale: 1.05))
            // Coffee table with a mug and books.
            d = min(d, roundBox(p, V3(0.22, 0.40, 1.45), V3(0.36, 0.022, 0.24), 0.015))
            for (x, z) in [(-0.10, 1.26), (0.54, 1.26), (-0.10, 1.64), (0.54, 1.64)] {
                d = min(d, limb(p, V3(x, 0, z), V3(x, 0.39, z), 0.016, 0.016))
            }
            d = min(d, cone(p, V3(0.08, 0.42, 1.36), 0.095, 0.036, 0.040))
            d = min(d, roundBox(p, V3(0.34, 0.445, 1.48), V3(0.12, 0.022, 0.085), 0.006))
            return min(d, pictureWall(p, back: 3.6))
        },
        // 4. Outdoors in the dark: what a night-vision camera is for.
        Scene(name: "camp", camera: Camera(position: V3(0, 1.45, 0), pitch: 0.13)) { p in
            var d = p.y + (bumps(p.x * 2.2, p.z * 2.2) - 0.5) * 0.10
            d = min(d, tent(p, V3(0.10, 0, 3.15)))
            d = min(d, tree(p, V3(-1.02, 0, 2.7), height: 3.1))
            d = min(d, tree(p, V3(1.25, 0, 4.3), height: 3.6))
            d = min(d, tree(p, V3(-0.35, 0, 5.4), height: 4.2))
            // A log to sit on and a ring of stones.
            d = min(d, limb(p, V3(0.10, 0.12, 1.62), V3(0.72, 0.13, 1.80), 0.12, 0.11))
            for i in 0..<8 {
                let a = Double(i) / 8 * 2 * .pi
                d = min(d, ellipsoid(p, V3(-0.24 + cos(a) * 0.24, 0.04, 1.62 + sin(a) * 0.24), V3(0.075, 0.06, 0.06)))
            }
            return d
        },
        // 5. The front camera.
        Scene(name: "selfie", camera: Camera(position: V3(0, 1.64, 0), pitch: 0.02), distance: { p in
            var pose = Pose()
            pose.rightElbow = V3(-0.27, 1.12, 0.02); pose.rightWrist = V3(-0.24, 0.90, -0.06)
            var d = 1.35 - p.z
            d = min(d, person(rotY(p - V3(0.0, 0, 0.55), 0.22), pose))
            return d
        }, frontCamera: true),
        // 6. Stairs, looking down.
        Scene(name: "stairs", camera: Camera(position: V3(0, 1.62, 0), pitch: 0.62)) { p in
            var d = min(p.x + 0.72, 0.72 - p.x)
            d = min(d, 4.6 - p.z)
            for i in 0..<11 {
                let z = 0.52 + Double(i) * 0.28
                d = min(d, roundBox(p, V3(0, -0.10 - Double(i) * 0.18, z), V3(0.9, 0.10, 0.155), 0.012))
            }
            d = min(d, p.y + 2.05)
            d = min(d, limb(p, V3(0.60, 0.92, 0.1), V3(0.60, -0.90, 3.0), 0.028, 0.028))
            return d
        },
    ]
}
