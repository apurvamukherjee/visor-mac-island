//
//  DeviceModels+SonyControls.swift
//  Visor
//

import AppKit
import SceneKit

extension DeviceModels {
    // MARK: Sony ULT WEAR controls

    /// The left cup's controls round the lower half of its back edge, from
    /// the paddle's tip down: a mic pinhole, NC/AMB, the power button with its
    /// Bluetooth mark, the light, USB-C and the 3.5 mm socket. Angles run from
    /// the top toward the back, which is +z in this cup's turned frame.
    static func ultControls(on cup: SCNNode, parts: UltParts) {
        func wall(_ degrees: Float, x: Float = 0.12, lift: Float = 0) -> (SIMD3<Float>, SIMD3<Float>) {
            let angle = -degrees * .pi / 180
            let (point, normal) = (rim(angle), rimNormal(angle))
            return (SIMD3(x, point.x + normal.x * lift, point.y + normal.y * lift), SIMD3(0, normal.x, normal.y))
        }
        let outward = SIMD3<Float>(1, 0, 0)
        let ink = NSColor(red: 0.1, green: 0.14, blue: 0.125, alpha: 0.95)

        ultButton(on: cup, parts: parts)

        let (pinAt, pinFacing) = wall(96, x: 0.112)
        cup.addChildNode(part(SCNSphere(radius: 0.0022), at: pinAt, facing: pinFacing, up: outward, material: parts.hole))

        let (ncAt, ncFacing) = wall(110)
        cup.addChildNode(placed(fine(roundedRect(0.042, 0.015, corner: 0.0075), depth: 0.006, chamfer: 0.0022, parts.shell),
                              at: ncAt, facing: ncFacing, up: outward))
        cup.addChildNode(decal(DeviceTextures.lettering("NC/AMB", font: NSFont(name: "AvenirNextCondensed-DemiBold", size: 60),
                                                        color: ink, canvas: NSSize(width: 256, height: 64)),
                               size: CGSize(width: 0.034, height: 0.0085), at: ncAt + ncFacing * 0.0031, facing: ncFacing, up: outward))

        let (powerAt, powerFacing) = wall(130)
        cup.addChildNode(placed(fine(NSBezierPath(ovalIn: NSRect(x: -0.0125, y: -0.0125, width: 0.025, height: 0.025)),
                                    depth: 0.006, chamfer: 0.0024, parts.shell), at: powerAt, facing: powerFacing, up: outward))
        cup.addChildNode(decal(DeviceTextures.symbol("power", tint: ink), size: CGSize(width: 0.016, height: 0.016),
                               at: powerAt + powerFacing * 0.0031, facing: powerFacing, up: outward))
        let (runeAt, runeFacing) = wall(130, x: 0.142)
        cup.addChildNode(decal(DeviceTextures.bluetoothRune(ink), size: CGSize(width: 0.01, height: 0.01),
                               at: runeAt + runeFacing * 0.0004, facing: runeFacing, up: outward))

        let (ledAt, ledFacing) = wall(141)
        cup.addChildNode(part(SCNSphere(radius: 0.0032), at: ledAt, facing: ledFacing, up: outward, material: parts.hole))
        let led = part(SCNSphere(radius: 0.0036), at: ledAt + ledFacing * 0.0004, facing: ledFacing, up: outward,
                       material: unlit(NSColor(red: 0.25, green: 0.5, blue: 1, alpha: 1)))
        led.opacity = 0
        // Pairing: the light double-blinks blue until the cups have turned in.
        let blink = SCNAction.sequence([.fadeIn(duration: 0.04), .wait(duration: 0.08), .fadeOut(duration: 0.06), .wait(duration: 0.08),
                                        .fadeIn(duration: 0.04), .wait(duration: 0.08), .fadeOut(duration: 0.06), .wait(duration: 0.36)])
        led.runAction(.sequence([.wait(duration: 0.3), .repeat(blink, count: 3), .fadeOpacity(to: 0.85, duration: 0.2)]))
        cup.addChildNode(led)

        let (usbAt, usbFacing) = wall(153)
        cup.addChildNode(placed(fine(roundedRect(0.036, 0.015, corner: 0.0075), depth: 0.003, chamfer: 0.0012, parts.shell),
                              at: usbAt, facing: usbFacing, up: outward))
        cup.addChildNode(placed(fine(roundedRect(0.026, 0.0085, corner: 0.00425), depth: 0.002, chamfer: 0, parts.hole),
                              at: usbAt + usbFacing * 0.0007, facing: usbFacing, up: outward))
        cup.addChildNode(placed(fine(roundedRect(0.016, 0.0024, corner: 0.0012), depth: 0.001, chamfer: 0, parts.mark),
                              at: usbAt + usbFacing * 0.0014, facing: usbFacing, up: outward))

        let (jackAt, jackFacing) = wall(169)
        cup.addChildNode(placed(fine(roundedRect(0.019, 0.019, corner: 0.0095, hole: 0.0035), depth: 0.002, chamfer: 0.0008, parts.shell),
                              at: jackAt + jackFacing * 0.0006, facing: jackFacing, up: outward))
        cup.addChildNode(placed(fine(roundedRect(0.012, 0.012, corner: 0.006), depth: 0.002, chamfer: 0, parts.hole),
                              at: jackAt, facing: jackFacing, up: outward))
    }

    /// The round ULT button low on the back of the cap, at about half past
    /// four seen from outside: shell-coloured, in a fine gap, the letters in
    /// holographic foil with their tops toward the disc. Pressed once the
    /// headset lands, it sends two rings out across the touch disc.
    static func ultButton(on cup: SCNNode, parts: UltParts) {
        let angle: Float = -128 * .pi / 180
        let (spot, facing) = (capPoint(angle, 0.3), capNormal(angle, 0.3))
        let up = SIMD3(discX, -discDrop, 0) - spot
        let button = SCNNode()
        button.addChildNode(placed(fine(roundedRect(0.047, 0.047, corner: 0.0235, hole: 0.0028), depth: 0.004, chamfer: 0, parts.seam),
                                 at: spot, facing: facing, up: up))
        let face = material(NSColor(red: 0.335, green: 0.38, blue: 0.364, alpha: 1), roughness: 0.5)
        button.addChildNode(placed(fine(roundedRect(0.041, 0.041, corner: 0.0205), depth: 0.007, chamfer: 0.0024, face),
                                 at: spot + facing * 0.0012, facing: facing, up: up))
        let letters = SCNNode(geometry: SCNPlane(width: 0.03, height: 0.015))
        letters.geometry?.firstMaterial = holographic(DeviceTextures.ultFoil)
        place(letters, at: spot + facing * 0.0049, facing: facing, up: up)
        button.addChildNode(letters)
        cup.addChildNode(button)

        let push = SCNAction.move(by: SCNVector3(facing * -0.003), duration: 0.06)
        let release = SCNAction.move(by: SCNVector3(facing * 0.003), duration: 0.18)
        release.timingMode = .easeOut
        button.runAction(.sequence([.wait(duration: 0.7), push, release]))

        for (index, delay) in [0.72, 0.86].enumerated() {
            let ring = SCNNode(geometry: shape(roundedRect(CGFloat(discRadius) * 2, CGFloat(discRadius) * 2, corner: CGFloat(discRadius),
                                                           hole: index == 0 ? 0.006 : 0.004), depth: 0.001, chamfer: 0,
                                               holographic(NSColor.white)))
            ring.eulerAngles.y = .pi / 2
            ring.position = SCNVector3(CGFloat(discX) + 0.003, CGFloat(-discDrop), 0)
            ring.opacity = 0
            // Gone before the cups start to turn in, so they never show edge-on.
            let spread = SCNAction.scale(to: 1.9, duration: 0.45)
            spread.timingMode = .easeOut
            ring.runAction(.sequence([.wait(duration: delay), .fadeOpacity(to: 0.95, duration: 0),
                                      .group([spread, .fadeOut(duration: 0.45)]), .removeFromParentNode()]))
            cup.addChildNode(ring)
        }
    }
}
