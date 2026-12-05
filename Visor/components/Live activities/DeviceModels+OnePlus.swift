//
//  DeviceModels+OnePlus.swift
//  Visor
//

import AppKit
import SceneKit

extension DeviceModels {
    // MARK: OnePlus Buds 3

    /// A matte Splendid Blue pebble of a case and two stemmed buds in mirror
    /// blue. The lid snaps up, the buds twirl out one after the other, each
    /// sends out a pairing ring as the case light blinks, then they hover,
    /// bobbing against each other.
    static func oneplusBuds() -> SCNNode {
        let finish = BudsFinish(
            case: material(NSColor(red: 0.45, green: 0.6, blue: 0.82, alpha: 1), roughness: 0.5, clearCoat: 0.2),
            shell: material(NSColor(red: 0.5, green: 0.64, blue: 0.86, alpha: 1), metalness: 0.45, roughness: 0.16, clearCoat: 1),
            chrome: material(NSColor(red: 0.6, green: 0.72, blue: 0.9, alpha: 1), metalness: 1, roughness: 0.07),
            tip: material(NSColor(red: 0.4, green: 0.53, blue: 0.72, alpha: 1), roughness: 0.75),
            dark: material(NSColor(white: 0.04, alpha: 1), roughness: 0.85),
            steel: material(NSColor(white: 0.75, alpha: 1), metalness: 1, roughness: 0.2),
            gold: material(NSColor(red: 0.9, green: 0.72, blue: 0.4, alpha: 1), metalness: 1, roughness: 0.25)
        )
        let root = SCNNode()
        let pebble = budsCase(finish)
        pebble.position.y = -0.44
        root.addChildNode(pebble)

        for (order, side) in [CGFloat(-1), 1].enumerated() {
            let bud = SCNNode()
            let body = oneplusBud(side: side, finish)
            body.eulerAngles.z = 0.12 * side
            bud.addChildNode(body)
            // Staggered like the product shot, one bud a little higher.
            twirlOut(bud, to: SCNVector3(0.42 * side, side < 0 ? 0.36 : 0.26, 0), from: pebble.position.y, order: order)
            root.addChildNode(bud)
        }
        return wrapped(root)
    }

    struct BudsFinish {
        let `case`, shell, chrome, tip, dark, steel, gold: SCNMaterial
    }

    /// Rises out of the open case on an arc, turning a full circle on the
    /// way, sends out two pairing rings, then hovers: the two buds bob and
    /// sway in opposite phase, so the pair never moves as one.
    private static func twirlOut(_ bud: SCNNode, to place: SCNVector3, from caseY: CGFloat, order: Int) {
        bud.position = SCNVector3(place.x * 0.3, caseY + 0.1, 0)
        bud.scale = SCNVector3(0.5, 0.5, 0.5)
        bud.opacity = 0
        let start = 0.75 + Double(order) * 0.3
        let rise = SCNAction.move(to: place, duration: 0.9)
        rise.timingFunction = { t in 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2) }
        let twirl = SCNAction.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 0.9)
        twirl.timingMode = .easeOut
        let grow = SCNAction.scale(to: 1, duration: 0.6)
        grow.timingMode = .easeOut
        let direction: CGFloat = order == 0 ? 1 : -1
        let bob = SCNAction.moveBy(x: 0, y: 0.035 * direction, z: 0, duration: 1.2)
        bob.timingMode = .easeInEaseOut
        let sway = SCNAction.rotateBy(x: 0, y: 0, z: 0.05 * direction, duration: 1.2)
        sway.timingMode = .easeInEaseOut
        bud.runAction(.sequence([
            .wait(duration: start),
            .group([rise, twirl, grow, .fadeIn(duration: 0.15)]),
            .repeatForever(.group([
                .sequence([bob, bob.reversed()]),
                .sequence([sway, sway.reversed()]),
            ])),
        ]))

        for beat in 0..<2 {
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.2, pipeRadius: 0.006))
            ring.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 0.9))
            ring.eulerAngles.x = .pi / 2
            ring.position.y = 0.05
            ring.opacity = 0
            ring.scale = SCNVector3(0.4, 0.4, 0.4)
            let spread = SCNAction.scale(to: 1.7, duration: 0.75)
            spread.timingMode = .easeOut
            ring.runAction(.sequence([
                .wait(duration: start + 1.0 + Double(beat) * 0.45),
                .fadeOpacity(to: 0.85, duration: 0),
                .group([spread, .fadeOut(duration: 0.75)]),
            ]))
            bud.addChildNode(ring)
        }
    }

    /// The pebble: base and lid are each a profile rounded at its outer
    /// corners, extruded and rolled at the edges, so they meet in a soft
    /// parting line. The lid swings open on a steel hinge at the back.
    private static func budsCase(_ finish: BudsFinish) -> SCNNode {
        let (width, depth, seam) = (CGFloat(0.74), CGFloat(0.36), CGFloat(0.06))
        let shell = SCNNode()

        let base = SCNNode(geometry: shape(cornerRect(width, 0.28, top: 0.03, bottom: 0.17), depth: depth, chamfer: 0.075, finish.case))
        base.position.y = -0.08
        shell.addChildNode(base)

        let hinge = SCNNode()
        hinge.position = SCNVector3(0, seam, -depth / 2)
        // The two corner radii must fit the lid's height, or the outline crosses itself and vanishes.
        let lid = SCNNode(geometry: shape(cornerRect(width, 0.16, top: 0.12, bottom: 0.03), depth: depth, chamfer: 0.05, finish.case))
        lid.name = "lid"
        lid.position = SCNVector3(0, 0.084, depth / 2)
        hinge.addChildNode(lid)
        shell.addChildNode(hinge)

        // The lid's dark lining, seen once it is up, and the wordmark on its front.
        let lining = SCNNode(geometry: SCNPlane(width: width - 0.16, height: depth - 0.14))
        lining.geometry?.firstMaterial = finish.dark
        lining.eulerAngles.x = .pi / 2
        lining.position.y = -0.0795
        lid.addChildNode(lining)
        let lettering = unlit(DeviceTextures.oneplusLogo)
        lettering.transparencyMode = .aOne
        let logo = SCNNode(geometry: SCNPlane(width: 0.34, height: 0.05))
        logo.geometry?.firstMaterial = lettering
        logo.position = SCNVector3(0, 0, depth / 2 + 0.001)
        lid.addChildNode(logo)

        let barrel = SCNCylinder(radius: 0.013, height: 0.32)
        barrel.radialSegmentCount = 32
        let pin = SCNNode(geometry: barrel)
        pin.geometry?.firstMaterial = finish.steel
        pin.eulerAngles.z = .pi / 2
        pin.position = SCNVector3(0, seam, -depth / 2 + 0.01)
        shell.addChildNode(pin)

        // The two bud wells in the open top, ringed by a thin steel lip.
        for side: CGFloat in [-1, 1] {
            let well = SCNPlane(width: 0.15, height: 0.22)
            well.cornerRadius = 0.07
            let hole = SCNNode(geometry: well)
            hole.geometry?.firstMaterial = finish.dark
            hole.eulerAngles.x = -.pi / 2
            hole.position = SCNVector3(0.17 * side, seam + 0.0015, -0.01)
            shell.addChildNode(hole)
            let lip = SCNNode(geometry: shape(roundedRect(0.17, 0.24, corner: 0.08, hole: 0.008), depth: 0.004, chamfer: 0.0015, finish.steel))
            lip.eulerAngles.x = -.pi / 2
            lip.position = SCNVector3(0.17 * side, seam + 0.002, -0.01)
            shell.addChildNode(lip)
        }

        caseFittings(on: shell, width: width, depth: depth, finish)

        let open = SCNAction.rotateTo(x: -1.8, y: 0, z: 0, duration: 0.5)
        // Snaps past the detent, then eases back onto it like a magnet-held lid.
        open.timingFunction = { t in 1 + 2.6 * pow(t - 1, 3) + 1.6 * pow(t - 1, 2) }
        hinge.runAction(.sequence([.wait(duration: 0.4), open]))
        return shell
    }

    /// The case's front light, its pairing button and the USB-C port.
    private static func caseFittings(on shell: SCNNode, width: CGFloat, depth: CGFloat, _ finish: BudsFinish) {
        let led = SCNNode(geometry: SCNCapsule(capRadius: 0.009, height: 0.05))
        led.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 1))
        led.eulerAngles.z = .pi / 2
        led.position = SCNVector3(0, -0.08, depth / 2 + 0.002)
        led.opacity = 0.15
        // Lights as the lid lifts, blinks with the pairing rings, then breathes.
        let blink = SCNAction.sequence([.fadeOpacity(to: 1, duration: 0.08), .wait(duration: 0.14), .fadeOpacity(to: 0.2, duration: 0.12)])
        let breathe = SCNAction.sequence([.fadeOpacity(to: 0.35, duration: 1), .fadeOpacity(to: 0.9, duration: 1)])
        led.runAction(.sequence([
            .wait(duration: 0.4), .fadeOpacity(to: 0.9, duration: 0.2), .wait(duration: 1.1),
            .repeat(blink, count: 3), .repeatForever(breathe),
        ]))
        shell.addChildNode(led)

        // The pairing button on the right side, and the USB-C port underneath.
        let button = SCNNode(geometry: SCNCapsule(capRadius: 0.012, height: 0.07))
        button.geometry?.firstMaterial = finish.case
        button.position = SCNVector3(width / 2 - 0.002, -0.1, 0)
        shell.addChildNode(button)
        let surround = SCNNode(geometry: SCNCapsule(capRadius: 0.014, height: 0.06))
        surround.geometry?.firstMaterial = finish.steel
        surround.eulerAngles.z = .pi / 2
        surround.position.y = -0.2205
        shell.addChildNode(surround)
        let port = SCNNode(geometry: SCNCapsule(capRadius: 0.01, height: 0.05))
        port.geometry?.firstMaterial = unlit(NSColor(white: 0.02, alpha: 1))
        port.eulerAngles.z = .pi / 2
        port.position.y = -0.2215
        shell.addChildNode(port)
    }

    /// One bud seen side-on, the stem dropping from a glossy head whose ear
    /// tip points toward the other bud (`side` is -1 left, 1 right).
    private static func oneplusBud(side: CGFloat, _ finish: BudsFinish) -> SCNNode {
        let bud = SCNNode()
        let inward = -side
        func add(_ geometry: SCNGeometry, _ body: SCNMaterial, at position: SCNVector3,
                 scale: SCNVector3 = SCNVector3(1, 1, 1), across: Bool = false) {
            let node = SCNNode(geometry: geometry)
            node.geometry?.firstMaterial = body
            node.position = position
            node.scale = scale
            if across { node.eulerAngles.z = .pi / 2 }
            bud.addChildNode(node)
        }
        let sphere = { (radius: CGFloat) in
            let ball = SCNSphere(radius: radius)
            ball.segmentCount = 64
            return ball
        }

        // The flat blade of a stem, its mirror touch pad set in a dark seam,
        // a mic grille at its foot and two gold charging contacts behind.
        add(SCNCapsule(capRadius: 0.05, height: 0.46), finish.chrome, at: SCNVector3(0, -0.17, 0), scale: SCNVector3(1, 1, 0.62))
        add(sphere(1), finish.dark, at: SCNVector3(0, -0.12, 0.0295), scale: SCNVector3(0.036, 0.118, 0.004))
        add(sphere(1), finish.chrome, at: SCNVector3(0, -0.12, 0.031), scale: SCNVector3(0.031, 0.11, 0.004))
        add(sphere(0.012), finish.dark, at: SCNVector3(0, 0.0, 0.03), scale: SCNVector3(1, 1, 0.3))
        add(sphere(0.046), meshGrille(NSColor(white: 0.4, alpha: 1)), at: SCNVector3(0, -0.4, 0), scale: SCNVector3(1, 0.5, 0.62))
        for drop: CGFloat in [-0.31, -0.35] {
            add(sphere(0.008), finish.gold, at: SCNVector3(0, drop, -0.03), scale: SCNVector3(1, 1, 0.4))
        }

        // The head, its vent on top and the in-ear sensor on its face.
        add(sphere(0.12), finish.shell, at: SCNVector3(0.05 * inward, 0.07, 0), scale: SCNVector3(1.15, 0.95, 1))
        let vent = SCNCylinder(radius: 0.028, height: 0.006)
        vent.radialSegmentCount = 48
        add(vent, meshGrille(NSColor(white: 0.35, alpha: 1)), at: SCNVector3(0.03 * inward, 0.182, 0))
        add(sphere(0.02), finish.dark, at: SCNVector3(0.08 * inward, 0.04, 0.108), scale: SCNVector3(1, 1.3, 0.4))

        // The nozzle and the silicone tip, open at its end.
        let nozzle = SCNCylinder(radius: 0.045, height: 0.08)
        nozzle.radialSegmentCount = 48
        add(nozzle, finish.shell, at: SCNVector3(0.17 * inward, 0.055, 0.015), across: true)
        add(sphere(0.082), finish.tip, at: SCNVector3(0.23 * inward, 0.055, 0.015), scale: SCNVector3(0.62, 1, 1))
        let mouth = SCNCylinder(radius: 0.026, height: 0.004)
        mouth.radialSegmentCount = 32
        add(mouth, finish.dark, at: SCNVector3(0.282 * inward, 0.055, 0.015), across: true)
        return bud
    }

    /// A rectangle centred on the origin with its top and bottom corners
    /// rounded separately, for the case halves that meet flat at the seam.
    static func cornerRect(_ width: CGFloat, _ height: CGFloat, top: CGFloat, bottom: CGFloat) -> NSBezierPath {
        let (left, right, low, high) = (-width / 2, width / 2, -height / 2, height / 2)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: left + bottom, y: low))
        path.line(to: NSPoint(x: right - bottom, y: low))
        path.appendArc(withCenter: NSPoint(x: right - bottom, y: low + bottom), radius: bottom, startAngle: 270, endAngle: 360)
        path.line(to: NSPoint(x: right, y: high - top))
        path.appendArc(withCenter: NSPoint(x: right - top, y: high - top), radius: top, startAngle: 0, endAngle: 90)
        path.line(to: NSPoint(x: left + top, y: high))
        path.appendArc(withCenter: NSPoint(x: left + top, y: high - top), radius: top, startAngle: 90, endAngle: 180)
        path.line(to: NSPoint(x: left, y: low + bottom))
        path.appendArc(withCenter: NSPoint(x: left + bottom, y: low + bottom), radius: bottom, startAngle: 180, endAngle: 270)
        path.close()
        return path
    }
}
