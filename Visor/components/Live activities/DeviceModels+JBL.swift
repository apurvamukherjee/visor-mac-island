//
//  DeviceModels+JBL.swift
//  Visor
//

import AppKit
import SceneKit

extension DeviceModels {
    // MARK: JBL Cinema SB510

    /// A slim matte bar with a perforated grille, a glossy control strip on
    /// top and the orange badge. It powers on as it settles: the status
    /// light sweeps open, then three bass notes thump it, each throwing an
    /// orange shockwave off the grille as the volume dots climb.
    static func jblBar() -> SCNNode {
        let (width, height, depth) = (CGFloat(2.6), CGFloat(0.3), CGFloat(0.44))
        let shell = material(NSColor(white: 0.1, alpha: 1), roughness: 0.55)
        let gloss = material(NSColor(white: 0.03, alpha: 1), roughness: 0.18, clearCoat: 1)
        let dark = unlit(NSColor(white: 0.015, alpha: 1))
        let root = SCNNode()

        // The side profile extruded the bar's length, so its ends roll over.
        let body = SCNNode(geometry: shape(roundedRect(depth, height, corner: 0.06), depth: width, chamfer: 0.07, shell))
        body.eulerAngles.y = .pi / 2
        root.addChildNode(body)

        root.addChildNode(barGrille(width: width - 0.16, front: depth / 2, gloss: gloss))
        root.addChildNode(barControls(top: height / 2, gloss: gloss))

        let badge = SCNNode(geometry: SCNPlane(width: 0.2, height: 0.075))
        badge.geometry?.firstMaterial = unlit(DeviceTextures.jblBadge)
        badge.position = SCNVector3(-0.98, 0, depth / 2 + 0.006)
        root.addChildNode(badge)

        // Brushed gunmetal bead along the top front edge.
        let bead = SCNCylinder(radius: 0.006, height: width - 0.2)
        bead.radialSegmentCount = 24
        let trim = SCNNode(geometry: bead)
        trim.geometry?.firstMaterial = material(NSColor(white: 0.38, alpha: 1), metalness: 1, roughness: 0.3)
        trim.eulerAngles.z = .pi / 2
        trim.position = SCNVector3(0, height / 2 - 0.018, depth / 2 - 0.018)
        root.addChildNode(trim)

        // Glossy inset end caps, and the ports and wall-mount slots behind.
        for side: CGFloat in [-1, 1] {
            let capShape = SCNPlane(width: depth - 0.16, height: height - 0.14)
            capShape.cornerRadius = 0.04
            let cap = SCNNode(geometry: capShape)
            cap.geometry?.firstMaterial = gloss
            cap.eulerAngles.y = .pi / 2 * side
            cap.position.x = (width / 2 + 0.0005) * side
            root.addChildNode(cap)

            let slot = SCNNode(geometry: SCNCapsule(capRadius: 0.012, height: 0.06))
            slot.geometry?.firstMaterial = dark
            slot.position = SCNVector3(0.75 * side, 0.03, -depth / 2 - 0.001)
            root.addChildNode(slot)

            let foot = SCNNode(geometry: SCNBox(width: 0.2, height: 0.03, length: 0.3, chamferRadius: 0.012))
            foot.geometry?.firstMaterial = material(NSColor(white: 0.04, alpha: 1), roughness: 0.95)
            foot.position = SCNVector3(1.05 * side, -height / 2 - 0.012, 0)
            root.addChildNode(foot)
        }
        let panelShape = SCNPlane(width: 0.5, height: 0.13)
        panelShape.cornerRadius = 0.02
        let panel = SCNNode(geometry: panelShape)
        panel.geometry?.firstMaterial = gloss
        panel.eulerAngles.y = .pi
        panel.position = SCNVector3(0, -0.02, -depth / 2 - 0.001)
        root.addChildNode(panel)
        // HDMI, optical and power.
        let ports: [(x: CGFloat, size: CGSize)] = [
            (-0.15, CGSize(width: 0.07, height: 0.03)), (0, CGSize(width: 0.04, height: 0.04)), (0.13, CGSize(width: 0.035, height: 0.035)),
        ]
        for (offset, size) in ports {
            let port = SCNNode(geometry: SCNPlane(width: size.width, height: size.height))
            port.geometry?.firstMaterial = dark
            port.eulerAngles.y = .pi
            port.position = SCNVector3(offset, -0.02, -depth / 2 - 0.002)
            root.addChildNode(port)
        }

        powerOn(root, front: depth / 2)
        return wrapped(root)
    }

    /// The perforated front in a slim glossy frame.
    private static func barGrille(width: CGFloat, front: CGFloat, gloss: SCNMaterial) -> SCNNode {
        let grille = SCNNode()
        let mesh = material(DeviceTextures.perforation, roughness: 0.9)
        mesh.diffuse.wrapS = .repeat
        mesh.diffuse.wrapT = .repeat
        // Mipmapped, or the holes shimmer into moiré at notch size.
        mesh.diffuse.mipFilter = .linear
        mesh.diffuse.contentsTransform = SCNMatrix4MakeScale(90, 7, 1)
        let face = SCNNode(geometry: shape(roundedRect(width, 0.17, corner: 0.035), depth: 0.008, chamfer: 0.003, mesh))
        face.position.z = front
        grille.addChildNode(face)
        let frame = SCNNode(geometry: shape(roundedRect(width + 0.03, 0.2, corner: 0.05, hole: 0.015), depth: 0.012, chamfer: 0.004, gloss))
        frame.position.z = front
        grille.addChildNode(frame)
        return grille
    }

    /// Power, input and volume down and up, each lit by its symbol, on a
    /// glossy strip across the top.
    private static func barControls(top: CGFloat, gloss: SCNMaterial) -> SCNNode {
        let controls = SCNNode()
        let stripShape = SCNPlane(width: 0.62, height: 0.15)
        stripShape.cornerRadius = 0.05
        let strip = SCNNode(geometry: stripShape)
        // Satin, not gloss: seen from above, gloss caught the studio light as a white bar.
        strip.geometry?.firstMaterial = material(NSColor(white: 0.035, alpha: 1), roughness: 0.4, clearCoat: 0.2)
        strip.eulerAngles.x = -.pi / 2
        strip.position = SCNVector3(0, top + 0.0005, 0.02)
        controls.addChildNode(strip)
        let key = material(NSColor(white: 0.14, alpha: 1), roughness: 0.35)
        for (index, symbol) in ["power", "arrow.right.to.line", "minus", "plus"].enumerated() {
            let x = CGFloat(index) * 0.13 - 0.195
            let disc = SCNCylinder(radius: 0.032, height: 0.01)
            disc.radialSegmentCount = 48
            let button = SCNNode(geometry: disc)
            button.geometry?.firstMaterial = key
            button.position = SCNVector3(x, top + 0.004, 0.02)
            controls.addChildNode(button)
            let glyph = unlit(DeviceTextures.symbol(symbol))
            glyph.transparencyMode = .aOne
            let icon = SCNNode(geometry: SCNPlane(width: 0.036, height: 0.036))
            icon.geometry?.firstMaterial = glyph
            icon.eulerAngles.x = -.pi / 2
            icon.position = SCNVector3(x, top + 0.0095, 0.02)
            controls.addChildNode(icon)
        }
        return controls
    }

    /// The power-on, timed to land once the glide in has settled (0.8 s):
    /// the status light sweeps, then three bass thumps a beat apart.
    private static func powerOn(_ root: SCNNode, front: CGFloat) {
        let status = SCNNode(geometry: SCNCapsule(capRadius: 0.006, height: 0.08))
        status.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 0.95))
        status.eulerAngles.z = .pi / 2
        status.position = SCNVector3(0, -0.06, front + 0.006)
        status.scale = SCNVector3(1, 0.05, 1)
        status.opacity = 0
        let sweep = SCNAction.customAction(duration: 0.45) { node, elapsed in
            let t = Float(elapsed / 0.45)
            node.scale.y = CGFloat(0.05 + 0.95 * (1 - pow(1 - t, 3)))
        }
        status.runAction(.sequence([
            .wait(duration: 0.85), .fadeIn(duration: 0.1), sweep, .wait(duration: 2.2), .fadeOpacity(to: 0.5, duration: 0.8),
        ]))
        root.addChildNode(status)

        let beats = [1.5, 1.95, 2.4]
        let swell = SCNAction.scale(to: 1.025, duration: 0.06)
        swell.timingMode = .easeOut
        let settle = SCNAction.scale(to: 1, duration: 0.3)
        settle.timingMode = .easeInEaseOut
        var thumps: [SCNAction] = []
        var clock = 0.0
        for beat in beats {
            thumps += [.wait(duration: beat - clock), swell, settle]
            clock = beat + 0.36
        }
        root.runAction(.sequence(thumps))

        let orange = NSColor(red: 1, green: 0.42, blue: 0.05, alpha: 1)
        for beat in beats {
            let wave = SCNNode(geometry: shape(roundedRect(2.5, 0.24, corner: 0.08, hole: 0.012), depth: 0.002, chamfer: 0, unlit(orange)))
            wave.position.z = front + 0.02
            wave.opacity = 0
            // Any wider and the rings run off the ends of the strip they are drawn in.
            let spread = SCNAction.scale(to: 1.1, duration: 0.65)
            spread.timingMode = .easeOut
            wave.runAction(.sequence([
                .wait(duration: beat), .fadeOpacity(to: 0.9, duration: 0),
                .group([spread, .fadeOut(duration: 0.65)]),
            ]))
            root.addChildNode(wave)
        }

        // The volume dots on the right climb with the beats, then go out.
        for dot in 0..<5 {
            let light = SCNNode(geometry: SCNCapsule(capRadius: 0.006, height: 0.026))
            light.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 1))
            light.eulerAngles.z = .pi / 2
            light.position = SCNVector3(0.86 + CGFloat(dot) * 0.045, -0.06, front + 0.006)
            light.opacity = 0
            light.runAction(.sequence([
                .wait(duration: 1.45 + Double(dot) * 0.24), .fadeOpacity(to: 0.95, duration: 0.08),
                .wait(duration: 3.0 - Double(dot) * 0.24), .fadeOut(duration: 0.5),
            ]))
            root.addChildNode(light)
        }
    }
}
