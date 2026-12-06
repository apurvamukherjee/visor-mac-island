//
//  DeviceModels+Sony.swift
//  Visor
//

import AppKit
import SceneKit

extension DeviceModels {
    // MARK: Sony ULT WEAR (WH-ULT900N)

    /// The headband's arc: its centre and the radius of its centreline. The
    /// arms run on from its ends almost straight down to the swivels.
    private static let bandCentre = CGPoint(x: 0, y: 0.1)
    private static let bandRadius: CGFloat = 0.33
    /// Where each swivel turns, at the foot of an arm: the cup and the paddle
    /// that holds it turn about the arm's axis to lie flat.
    private static let swivel = SIMD2<Float>(0.352, -0.032)

    struct UltParts {
        let shell, disc, leather, seam, mark, hole, mesh: SCNMaterial
    }

    /// Forest Gray, as the headset stands on a desk: a padded band whose arms
    /// drop into swivels, and on each a cup of three stacked layers, the
    /// cushion, a straight-walled body and a cap that slopes in to a flat
    /// touch disc. A paddle from the swivel runs down the back of each cup in
    /// its recess, the mic mesh beside it. The left cup carries the controls
    /// round its back edge and the ULT button on its cap; SONY runs down the
    /// left arm, both printed in holographic foil. It arrives with its cups
    /// swivelled flat to show their faces, presses ULT, then turns its cups in
    /// to face each other.
    static func sonyUltWear() -> SCNNode {
        // Sampled from Sony's own renders: about #535E5A, a cool sage grey,
        // matte, and every part matched to it, the earpads a shade deeper.
        let leather = material(NSColor(red: 0.27, green: 0.31, blue: 0.295, alpha: 1), roughness: 0.48, clearCoat: 0.1)
        leather.normal.contents = DeviceTextures.vinylGrain
        leather.normal.intensity = 0.25
        leather.normal.wrapS = .repeat
        leather.normal.wrapT = .repeat
        leather.normal.contentsTransform = SCNMatrix4MakeScale(10, 10, 1)
        let parts = UltParts(
            shell: material(NSColor(red: 0.325, green: 0.369, blue: 0.353, alpha: 1), roughness: 0.62),
            disc: material(NSColor(red: 0.325, green: 0.369, blue: 0.353, alpha: 1), roughness: 0.5, clearCoat: 0.06),
            leather: leather,
            seam: material(NSColor(red: 0.106, green: 0.149, blue: 0.133, alpha: 1), roughness: 0.85),
            mark: material(NSColor(red: 0.2, green: 0.235, blue: 0.222, alpha: 1), roughness: 0.5),
            hole: unlit(NSColor(white: 0.02, alpha: 1)),
            mesh: grilleMesh()
        )
        let root = SCNNode()
        ultBand(on: root, parts: parts)

        for side: CGFloat in [-1, 1] {
            let pivot = SCNNode()
            pivot.position = SCNVector3(CGFloat(swivel.x) * side, CGFloat(swivel.y), 0)
            let cup = ultCup(side: side, parts: parts)
            // The cushion's face sits 0.2 either side of centre, the cup's middle 0.25 down.
            cup.position = SCNVector3((0.2 - CGFloat(swivel.x)) * side, -0.25 - CGFloat(swivel.y), 0)
            if side < 0 { cup.eulerAngles.y = .pi }
            pivot.addChildNode(cup)
            root.addChildNode(pivot)

            // Flat by the first action, not here: the scene sizes its shadow
            // from the bounding box, which must be the headset as worn.
            let flat = SCNAction.rotateTo(x: 0, y: .pi / 2 * -side, z: 0, duration: 0)
            let turnIn = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.6)
            turnIn.timingFunction = { t in 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2) }
            pivot.runAction(.sequence([flat, .wait(duration: side < 0 ? 1.2 : 1.35), turnIn]))
        }
        root.position.y = 0.005
        return wrapped(root)
    }

    /// The headset's own entrance: it drops in with its cups flat to the
    /// camera, thumps as ULT is pressed, and once the cups have turned in it
    /// sweeps round to its left side, the ULT button and the SONY on the arm,
    /// easing into the slow turn.
    static func dropIn(_ model: SCNNode, scale: Float) {
        model.scale = SCNVector3(scale * 0.6, scale * 0.6, scale * 0.6)
        model.position.y = 0.35
        let drop = SCNAction.group([.move(to: SCNVector3(0, 0, 0), duration: 0.55), .scale(to: CGFloat(scale), duration: 0.55)])
        drop.timingFunction = { t in 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2) }
        let swell = SCNAction.scale(to: CGFloat(scale) * 1.04, duration: 0.07)
        swell.timingMode = .easeOut
        let settle = SCNAction.scale(to: CGFloat(scale), duration: 0.3)
        settle.timingMode = .easeInEaseOut

        // A cubic that starts at rest and ends at exactly the turntable's speed.
        let sweep: CGFloat = 1.1
        let sweepTime: TimeInterval = 1.4
        let endSpeed = Float(2 * Double.pi / 14 * sweepTime / Double(sweep))
        let round = SCNAction.rotateBy(x: 0, y: sweep, z: 0, duration: sweepTime)
        round.timingFunction = { t in (3 - endSpeed) * t * t + (endSpeed - 2) * t * t * t }
        let spin = SCNAction.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 14))
        model.runAction(.sequence([drop, .wait(duration: 0.15), swell, settle, .wait(duration: 0.53), round, spin]))
    }

    // MARK: Band

    /// The padded crown between two collars, the sliders' seams, then the
    /// arms down to the swivel blocks, SONY on the left one and the red R
    /// inside the right.
    private static func ultBand(on root: SCNNode, parts: UltParts) {
        func arc(_ from: CGFloat, _ end: CGFloat, radius: CGFloat = bandRadius) -> [CGPoint] {
            let steps = max(2, Int(abs(end - from) / 1.5))
            return (0...steps).map { step in
                let angle = (from + (end - from) * CGFloat(step) / CGFloat(steps)) * .pi / 180
                return CGPoint(x: bandCentre.x + radius * cos(angle), y: bandCentre.y + radius * sin(angle))
            }
        }
        func add(_ line: [CGPoint], thickness: CGFloat, width: CGFloat, chamfer: CGFloat, _ body: SCNMaterial) {
            root.addChildNode(SCNNode(geometry: shape(strip(line, thickness: thickness), depth: width, chamfer: chamfer, body)))
        }
        add(arc(45, 135), thickness: 0.036, width: 0.084, chamfer: 0.014, parts.shell)
        // The cushion under the crown, in the same protein leather as the earpads.
        add(arc(48, 132, radius: bandRadius - 0.027), thickness: 0.022, width: 0.072, chamfer: 0.009, parts.leather)

        for side: CGFloat in [-1, 1] {
            func mirrored(_ line: [CGPoint]) -> [CGPoint] { line.map { CGPoint(x: $0.x * side, y: $0.y) } }
            add(mirrored(arc(41, 45)), thickness: 0.04, width: 0.09, chamfer: 0.007, parts.shell)
            // With the band closed no steel shows, only a dark seam under the collar.
            add(mirrored(arc(36, 41.5)), thickness: 0.026, width: 0.07, chamfer: 0.004, parts.seam)
            let foot = CGPoint(x: CGFloat(swivel.x), y: -0.004)
            let shoulder = CGPoint(x: bandCentre.x + bandRadius, y: bandCentre.y)
            let straight = (0...6).map { step in
                let t = CGFloat(step) / 6
                return CGPoint(x: foot.x + (shoulder.x - foot.x) * t, y: foot.y + (shoulder.y - foot.y) * t)
            }
            add(mirrored(straight + arc(0, 36.5).dropFirst()), thickness: 0.032, width: 0.078, chamfer: 0.013, parts.shell)

            // The block the swivel turns in, and the parting line under it.
            let block = SCNNode(geometry: shape(roundedRect(0.036, 0.074, corner: 0.016), depth: 0.03, chamfer: 0.006, parts.shell))
            block.eulerAngles.x = .pi / 2
            block.position = SCNVector3(CGFloat(swivel.x) * side, -0.016, 0)
            root.addChildNode(block)
            let parting = SCNNode(geometry: shape(roundedRect(0.034, 0.072, corner: 0.015), depth: 0.002, chamfer: 0, parts.seam))
            parting.eulerAngles.x = .pi / 2
            parting.position = SCNVector3(CGFloat(swivel.x) * side, CGFloat(swivel.y) + 0.001, 0)
            root.addChildNode(parting)
        }
        root.addChildNode(sonyFoil(on: CGPoint(x: -bandCentre.x - bandRadius, y: bandCentre.y),
                                   to: CGPoint(x: -CGFloat(swivel.x), y: -0.004), thickness: 0.032))
        root.addChildNode(rightMarker())
    }

    /// SONY in holographic foil on the outer face of the left arm, reading
    /// up it with the letters' tops to the back, as printed: the right arm's
    /// reads down it, so the two match seen from behind.
    private static func sonyFoil(on top: CGPoint, to bottom: CGPoint, thickness: CGFloat) -> SCNNode {
        let down = simd_normalize(SIMD3(Float(bottom.x - top.x), Float(bottom.y - top.y), 0))
        let outward = SIMD3(down.y, -down.x, 0)
        let foil = SCNNode(geometry: SCNPlane(width: 0.088, height: 0.026))
        foil.geometry?.firstMaterial = holographic(DeviceTextures.sonyFoil)
        let middle = SIMD3(Float(top.x + bottom.x) / 2, Float(top.y + bottom.y) / 2, 0)
        foil.simdPosition = middle + outward * Float(thickness / 2 + 0.0012)
        foil.simdOrientation = simd_quatf(simd_float3x3(columns: (-down, SIMD3(0, 0, -1), outward)))
        return foil
    }

    /// The red R on the inside of the right arm, just under the slider.
    private static func rightMarker() -> SCNNode {
        let angle: CGFloat = 30 * .pi / 180
        let inward = SIMD3(-Float(cos(angle)), -Float(sin(angle)), 0)
        let along = SIMD3(-Float(sin(angle)), Float(cos(angle)), 0)
        let reach = Float(bandRadius) - 0.032 / 2 - 0.0012
        let point = SIMD3(Float(bandCentre.x), Float(bandCentre.y), 0) - inward * reach
        let marker = SCNNode(geometry: SCNPlane(width: 0.015, height: 0.015))
        let print = unlit(DeviceTextures.rightMarker)
        print.transparencyMode = .aOne
        marker.geometry?.firstMaterial = print
        place(marker, at: point, facing: inward, up: along)
        return marker
    }

    // MARK: Cup

    /// The cup's outline: a superellipse taller than wide, `angle` measured
    /// from the top toward the back. Returns (y, z) in the cup's frame.
    static func rim(_ angle: Float, scale: Float = 1) -> SIMD2<Float> {
        let (cosine, sine) = (cos(angle), sin(angle))
        let power: Float = 2 / 2.6
        return SIMD2(0.2 * scale * copysign(pow(abs(cosine), power), cosine),
                     -0.168 * scale * copysign(pow(abs(sine), power), sine))
    }

    /// The outward direction of the rim at `angle`, in (y, z).
    static func rimNormal(_ angle: Float) -> SIMD2<Float> {
        let tangent = rim(angle + 0.002) - rim(angle - 0.002)
        let normal = simd_normalize(SIMD2(-tangent.y, tangent.x))
        return simd_dot(normal, rim(angle)) < 0 ? -normal : normal
    }

    // The cup's layers along its axis, from the cushion's face (0) outward.
    static let padTop: Float = 0.088
    static let bodyTop: Float = 0.152
    static let discX: Float = 0.214
    static let discRadius: Float = 0.106
    static let discDrop: Float = 0.012

    /// A point on the sloping cap: `t` runs from its foot on the body (0) to
    /// the edge of the touch disc (1), the profile bowed outward a little.
    static func capPoint(_ angle: Float, _ t: Float) -> SIMD3<Float> {
        let foot = rim(angle, scale: 0.975)
        let edge = SIMD2(-discDrop + discRadius * cos(angle), -discRadius * sin(angle))
        let across = foot + (edge - foot) * t
        let rise = 1.35 * t - 0.35 * t * t
        return SIMD3(bodyTop - 0.002 + (discX - bodyTop + 0.002) * rise, across.x, across.y)
    }

    static func capNormal(_ angle: Float, _ t: Float) -> SIMD3<Float> {
        let around = capPoint(angle + 0.003, t) - capPoint(angle - 0.003, t)
        let up = capPoint(angle, min(t + 0.01, 1)) - capPoint(angle, max(t - 0.01, 0))
        return simd_normalize(simd_cross(up, around))
    }

    /// One cup in its own frame, the touch disc toward +x. The left cup is
    /// turned half round to face out the other way, so its back, where the
    /// controls are, is +z here.
    private static func ultCup(side: CGFloat, parts: UltParts) -> SCNNode {
        let cup = SCNNode()
        // Shapes extrude along their own z; a quarter turn points that along the cup's axis.
        func layer(_ outline: NSBezierPath, depth: Float, chamfer: CGFloat, _ body: SCNMaterial, from x: Float) {
            let node = SCNNode(geometry: shape(outline, depth: CGFloat(depth), chamfer: chamfer, body))
            node.eulerAngles.y = .pi / 2
            node.position.x = CGFloat(x + depth / 2)
            cup.addChildNode(node)
        }
        let opening = NSBezierPath(ovalIn: NSRect(x: -0.082, y: -0.118, width: 0.164, height: 0.244))
        let cushion = rimPath(scale: 0.99)
        cushion.append(opening.reversed)
        layer(cushion, depth: padTop, chamfer: 0.036, parts.leather, from: 0)
        layer(rimPath(scale: 1), depth: bodyTop - padTop, chamfer: 0.007, parts.shell, from: padTop)
        // The parting lines: where the body meets the cushion, and the step up to the cap.
        for (x, scale) in [(padTop - 0.001, Float(0.995)), (bodyTop - 0.0015, Float(0.99))] {
            let line = rimPath(scale: scale + 0.012)
            line.append(rimPath(scale: scale).reversed)
            layer(line, depth: 0.003, chamfer: 0, parts.seam, from: x)
        }

        let cap = SCNNode(geometry: loft(rings: 16, around: 144) { ring, step in
            capPoint(Float(step) / 144 * 2 * .pi, Float(ring) / 16)
        })
        cap.geometry?.firstMaterial = parts.shell
        cup.addChildNode(cap)
        let disc = SCNNode(geometry: fan(around: 144) { step in
            let angle = Float(step) / 144 * 2 * .pi
            return SIMD3(discX, -discDrop + discRadius * cos(angle), -discRadius * sin(angle))
        })
        disc.geometry?.firstMaterial = parts.disc
        cup.addChildNode(disc)

        // The driver cover deep in the cushion, with its L or R.
        let cloth = SCNNode(geometry: shape(NSBezierPath(ovalIn: NSRect(x: -0.08, y: -0.116, width: 0.16, height: 0.24)),
                                            depth: 0.002, chamfer: 0, fabric()))
        cloth.eulerAngles.y = .pi / 2
        cloth.position.x = 0.022
        cup.addChildNode(cloth)
        let letter = unlit(DeviceTextures.lettering(side < 0 ? "L" : "R", font: NSFont(name: "AvenirNext-DemiBold", size: 96),
                                                    color: NSColor(white: 0.36, alpha: 1), canvas: NSSize(width: 128, height: 128)))
        letter.transparencyMode = .aOne
        let mark = SCNNode(geometry: SCNPlane(width: 0.05, height: 0.05))
        mark.geometry?.firstMaterial = letter
        mark.eulerAngles.y = -.pi / 2
        mark.position = SCNVector3(0.02, 0.03, 0)
        cup.addChildNode(mark)

        ultPaddle(on: cup, side: Float(side), parts: parts)
        if side < 0 {
            ultControls(on: cup, parts: parts)
        }
        return cup
    }

    /// The paddle that holds the cup: from under the swivel block it runs
    /// down the back of the cup, from the cap's edge toward the cushion,
    /// standing a little proud of the wall and ending in a rounded tip at
    /// mid-height. The feed-forward mic's mesh fills the recess beside it.
    private static func ultPaddle(on cup: SCNNode, side: Float, parts: UltParts) {
        let (rings, around) = (40, 28)
        let paddle = SCNNode(geometry: loft(rings: rings, around: around) { ring, step in
            let along = Float(ring) / Float(rings)
            let angle = (-0.06 + 1.56 * along) * side
            // The last stretch narrows on a quarter circle to a rounded tip.
            let tip = along > 0.86 ? (1 - pow((along - 0.86) / 0.14, 2)).squareRoot() : 1
            // Around the section: a rounded rectangle, wide along the cup's axis.
            let turn = Float(step) / Float(around) * 2 * .pi * side
            let (cosine, sine) = (cos(turn), sin(turn))
            let across = 0.033 * max(tip, 0.08) * copysign(pow(abs(cosine), 0.45), cosine)
            let proud = 0.005 + 0.0095 * max(tip, 0.35) * copysign(pow(abs(sine), 0.45), sine)
            let (point, normal) = (rim(angle), rimNormal(angle))
            let x = 0.168 - 0.046 * along + across
            return SIMD3(x, point.x + normal.x * proud, point.y + normal.y * proud)
        })
        paddle.geometry?.firstMaterial = parts.shell
        cup.addChildNode(paddle)

        let mesh = SCNNode(geometry: sheet(rows: 6, columns: 40) { row, column in
            // Columns always run toward the back, so the patch faces out on either cup.
            let along = Float(side > 0 ? column : 40 - column) / 40
            let angle = (0.26 + 0.78 * along) * side
            let (point, normal) = (rim(angle), rimNormal(angle))
            let x = 0.094 + 0.03 * Float(row) / 6 - 0.012 * along
            return SIMD3(x, point.x + normal.x * 0.0012, point.y + normal.y * 0.0012)
        })
        mesh.geometry?.firstMaterial = parts.mesh
        cup.addChildNode(mesh)
    }

    // MARK: Helpers

    /// The holographic foil on the SONY and the ULT button: silver whose
    /// rainbow shifts with the angle it is seen from, so it moves across the
    /// letters as the headset turns, as diffraction foil does.
    static func holographic(_ mask: Any) -> SCNMaterial {
        let foil = unlit(mask)
        foil.transparencyMode = .aOne
        foil.shaderModifiers = [.fragment: """
            float3 n = normalize(_surface.normal);
            float3 v = normalize(_surface.view);
            float2 uv = _surface.diffuseTexcoord;
            float hue = fract(uv.x * 0.9 - uv.y * 0.3 + dot(n, v) * 1.7 + scn_frame.time * 0.1);
            float3 rainbow = 0.5 + 0.5 * cos(6.28318 * (hue + float3(0.0, 0.33, 0.67)));
            _output.color.rgb = mix(float3(0.84, 0.87, 0.92), rainbow, 0.6) * _output.color.a;
            """]
        return foil
    }

    /// The mic mesh: a neutral grey a step lighter than the shell, finely
    /// perforated, with a metal's sheen.
    private static func grilleMesh() -> SCNMaterial {
        let mesh = material(DeviceTextures.fineMesh, metalness: 0.5, roughness: 0.45)
        mesh.diffuse.wrapS = .repeat
        mesh.diffuse.wrapT = .repeat
        mesh.diffuse.mipFilter = .linear
        mesh.diffuse.contentsTransform = SCNMatrix4MakeScale(46, 10, 1)
        return mesh
    }

    private static func fabric() -> SCNMaterial {
        let cloth = material(DeviceTextures.perforation, roughness: 0.95)
        cloth.multiply.contents = NSColor(red: 0.9, green: 1, blue: 0.98, alpha: 1)
        cloth.diffuse.wrapS = .repeat
        cloth.diffuse.wrapT = .repeat
        cloth.diffuse.mipFilter = .linear
        cloth.diffuse.contentsTransform = SCNMatrix4MakeScale(30, 30, 1)
        return cloth
    }

    private static func rimPath(scale: Float) -> NSBezierPath {
        let path = NSBezierPath()
        for step in 0..<180 {
            let point = rim(Float(step) / 180 * 2 * .pi, scale: scale)
            let flat = NSPoint(x: CGFloat(-point.y), y: CGFloat(point.x))
            if step == 0 {
                path.move(to: flat)
            } else {
                path.line(to: flat)
            }
        }
        path.close()
        return path
    }

}
