//
//  DeviceModels.swift
//  Visor
//

import AppKit
import SceneKit

/// Every model is built from SceneKit primitives, so the app ships no 3D
/// assets and no licences to credit. They are close, not exact: swap a
/// `node(for:)` case for a loaded USDZ if a real model turns up.
enum DeviceModels {
    /// Seconds for one slow turn once the model has settled.
    private static let turn: TimeInterval = 14
    /// Seconds for the fast first turn it arrives with.
    private static let spinIn: TimeInterval = 1.4

    /// Shows every model once in a 2-pt window off screen. A scene's first
    /// frame pays for shader compilation and the studio's reflection map
    /// (about 230 ms), which otherwise lands as the notch opens. A real view
    /// keeps that cost to ~10 MB; `SCNRenderer.snapshot` did the same job
    /// but held ~32 MB of GPU memory for the life of the app (measured).
    @MainActor static func prewarm() {
        Task { @MainActor in
            // Out of the way of launch, which has its own windows to draw.
            try? await Task.sleep(for: .seconds(3))
            let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 2, height: 2),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.ignoresMouseEvents = true
            window.sharingType = .none
            window.orderFrontRegardless()
            for kind in DeviceKind.allCases {
                let view = SCNView(frame: NSRect(x: 0, y: 0, width: 2, height: 2))
                view.antialiasingMode = .multisampling4X
                view.scene = scene(for: kind)
                window.contentView?.addSubview(view)
                try? await Task.sleep(for: .milliseconds(400))
                view.removeFromSuperview()
            }
            window.orderOut(nil)
        }
    }

    static func scene(for kind: DeviceKind) -> SCNScene {
        let scene = SCNScene()
        scene.lightingEnvironment.contents = DeviceTextures.studio
        scene.lightingEnvironment.intensity = 2.8

        let model = node(for: kind)
        let (low, high) = model.boundingBox
        let footprint = CGFloat(max(high.x - low.x, high.z - low.z)) * CGFloat(kind.scale)

        // Arrives small and spinning fast, then eases into the slow turn.
        // The ease ends at exactly the turntable's speed, so there is no
        // hitch where one action hands over to the next.
        model.scale = SCNVector3(kind.scale * 0.55, kind.scale * 0.55, kind.scale * 0.55)
        model.eulerAngles.y = -.pi / 5
        let grow = SCNAction.scale(to: CGFloat(kind.scale), duration: 0.7)
        // Ease-out-back: a few percent past full size, then settles, like a thing set down.
        grow.timingFunction = { t in 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2) }
        let arrive = SCNAction.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: spinIn)
        let endSpeed = Float(spinIn / turn)
        arrive.timingFunction = { t in (1 - endSpeed) * (1 - pow(1 - t, 3)) + endSpeed * t }
        let spin = SCNAction.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: turn))
        model.runAction(.group([grow, .sequence([arrive, spin])]))
        scene.rootNode.addChildNode(model)

        // A soft contact shadow that stays put while the model turns above it.
        let shadow = SCNNode(geometry: SCNPlane(width: footprint * 1.1, height: footprint * 0.45))
        shadow.geometry?.firstMaterial = unlit(DeviceTextures.contactShadow)
        shadow.geometry?.firstMaterial?.writesToDepthBuffer = false
        shadow.geometry?.firstMaterial?.transparencyMode = .aOne
        shadow.eulerAngles.x = -.pi / 2
        shadow.position.y = low.y * CGFloat(kind.scale) - 0.04
        shadow.opacity = 0
        shadow.runAction(.fadeOpacity(to: 0.55, duration: 0.6))
        scene.rootNode.addChildNode(shadow)

        let camera = SCNNode()
        camera.name = "camera"
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 28
        camera.position = SCNVector3(0, 0.55, 4)
        camera.look(at: SCNVector3(0, -0.05, 0))
        scene.rootNode.addChildNode(camera)
        return scene
    }

    private static func node(for kind: DeviceKind) -> SCNNode {
        switch kind {
        case .airpods: airpods()
        case .oneplusBuds: oneplusBuds()
        case .jblBar: jblBar()
        case .marshallMajor: marshallMajor()
        }
    }

    // MARK: AirPods

    // The buds are the subject; the case sits small beneath them.
    private static func airpods() -> SCNNode {
        let white = material(NSColor(white: 0.97, alpha: 1), roughness: 0.22, clearCoat: 0.8)
        let tip = material(NSColor(white: 0.86, alpha: 1), roughness: 0.75)
        let mesh = material(NSColor(white: 0.12, alpha: 1), roughness: 0.8)
        let grille = meshGrille(NSColor(white: 0.25, alpha: 1))
        let root = SCNNode()

        let shell = earCase(size: SCNVector3(0.62, 0.46, 0.24), chamfer: 0.11, body: white, seam: 0.1)
        // The lanyard loop on the right edge, the USB-C port and speaker holes underneath.
        let loop = SCNNode(geometry: SCNTorus(ringRadius: 0.035, pipeRadius: 0.009))
        loop.geometry?.firstMaterial = material(NSColor(white: 0.8, alpha: 1), metalness: 1, roughness: 0.2)
        loop.eulerAngles.z = .pi / 2
        loop.position = SCNVector3(0.31, -0.12, 0)
        shell.addChildNode(loop)
        let port = SCNNode(geometry: SCNCapsule(capRadius: 0.012, height: 0.08))
        port.geometry?.firstMaterial = mesh
        port.eulerAngles.z = .pi / 2
        port.position = SCNVector3(0, -0.229, 0)
        shell.addChildNode(port)
        for offset: CGFloat in [-0.13, -0.1, 0.1, 0.13] {
            let hole = SCNNode(geometry: SCNSphere(radius: 0.008))
            hole.geometry?.firstMaterial = mesh
            hole.position = SCNVector3(offset, -0.229, 0)
            shell.addChildNode(hole)
        }
        shell.position.y = -0.42
        root.addChildNode(shell)

        for side: CGFloat in [-1, 1] {
            let bud = earbud(side: side, shell: white, tip: tip,
                             stem: Stem(length: 0.34, flatten: 1, taper: 0.85, cap: grille, strip: tip))
            liftOut(bud, to: SCNVector3(0.4 * side, 0.3, 0), from: shell.position.y, order: side < 0 ? 0 : 1)
            root.addChildNode(bud)
        }
        return wrapped(root)
    }

    // MARK: OnePlus Buds 3

    private static func oneplusBuds() -> SCNNode {
        // Mirror-polished steel blue: the buds read as chrome, the case as matte.
        let chrome = material(NSColor(red: 0.58, green: 0.7, blue: 0.88, alpha: 1), metalness: 1, roughness: 0.08)
        let tip = material(NSColor(red: 0.42, green: 0.58, blue: 0.78, alpha: 1), roughness: 0.7)
        let matte = material(NSColor(red: 0.47, green: 0.64, blue: 0.84, alpha: 1), roughness: 0.42, clearCoat: 0.25)
        let root = SCNNode()

        let shell = earCase(size: SCNVector3(0.7, 0.46, 0.36), chamfer: 0.12, body: matte, seam: -0.15)
        // Unlit: polished lettering disappeared into the matte blue in renders.
        let lettering = unlit(DeviceTextures.oneplusLogo)
        lettering.transparencyMode = .aOne
        let logo = SCNNode(geometry: SCNPlane(width: 0.4, height: 0.06))
        logo.geometry?.firstMaterial = lettering
        // On the lid, so it lifts with it.
        let lid = shell.childNode(withName: "lid", recursively: true)
        logo.position = SCNVector3(0, 0, 0.181)
        lid?.addChildNode(logo)
        shell.position.y = -0.44
        root.addChildNode(shell)

        for side: CGFloat in [-1, 1] {
            let bud = earbud(side: side, shell: chrome, tip: tip,
                             stem: Stem(length: 0.44, flatten: 0.7, taper: 0.8, cap: meshGrille(NSColor(white: 0.55, alpha: 1)), strip: nil))
            // Staggered like the product shot, one bud a little lower.
            liftOut(bud, to: SCNVector3(0.42 * side, side < 0 ? 0.36 : 0.26, 0), from: shell.position.y, order: side < 0 ? 0 : 1)
            root.addChildNode(bud)
        }
        return wrapped(root)
    }

    // MARK: JBL Cinema SB510

    private static func jblBar() -> SCNNode {
        let shell = material(NSColor(white: 0.1, alpha: 1), roughness: 0.55)
        let root = SCNNode()

        let body = SCNNode(geometry: SCNBox(width: 2.6, height: 0.3, length: 0.44, chamferRadius: 0.07))
        body.geometry?.firstMaterial = shell
        root.addChildNode(body)

        let grille = SCNNode(geometry: SCNPlane(width: 2.44, height: 0.2))
        let grilleMaterial = SCNMaterial()
        grilleMaterial.lightingModel = .physicallyBased
        grilleMaterial.diffuse.contents = DeviceTextures.perforation
        grilleMaterial.diffuse.wrapS = .repeat
        grilleMaterial.diffuse.wrapT = .repeat
        grilleMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(40, 3.3, 1)
        grilleMaterial.roughness.contents = 0.9
        grille.geometry?.firstMaterial = grilleMaterial
        grille.position = SCNVector3(0, -0.005, 0.2215)
        root.addChildNode(grille)

        let badge = SCNNode(geometry: SCNPlane(width: 0.2, height: 0.075))
        badge.geometry?.firstMaterial = unlit(DeviceTextures.jblBadge)
        badge.position = SCNVector3(-1.0, -0.005, 0.224)
        root.addChildNode(badge)

        // Power, input and volume on top, and a white status light behind the grille.
        let key = material(NSColor(white: 0.16, alpha: 1), roughness: 0.35)
        for offset: CGFloat in [-0.18, -0.06, 0.06, 0.18] {
            let button = SCNNode(geometry: SCNCylinder(radius: 0.028, height: 0.012))
            button.geometry?.firstMaterial = key
            button.position = SCNVector3(offset, 0.152, 0.02)
            root.addChildNode(button)
        }
        // Brushed gunmetal band along the top front edge.
        let trim = SCNNode(geometry: SCNBox(width: 2.5, height: 0.012, length: 0.02, chamferRadius: 0.005))
        trim.geometry?.firstMaterial = material(NSColor(white: 0.35, alpha: 1), metalness: 1, roughness: 0.32)
        trim.position = SCNVector3(0, 0.128, 0.212)
        root.addChildNode(trim)

        // Powers on as it arrives: the status light sweeps open, then settles dim.
        let status = SCNNode(geometry: SCNCapsule(capRadius: 0.006, height: 0.06))
        status.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 0.9))
        status.eulerAngles.z = .pi / 2
        status.position = SCNVector3(0, -0.07, 0.224)
        status.scale = SCNVector3(1, 0.05, 1)
        status.opacity = 0
        let sweep = SCNAction.customAction(duration: 0.45) { node, elapsed in
            let t = Float(elapsed / 0.45)
            node.scale.y = CGFloat(0.05 + 0.95 * (1 - pow(1 - t, 3)))
        }
        status.runAction(.sequence([
            .wait(duration: 0.5), .fadeIn(duration: 0.1), sweep, .wait(duration: 0.6), .fadeOpacity(to: 0.55, duration: 0.8),
        ]))
        root.addChildNode(status)

        // The bass driver's first note: a tiny vertical pulse of the whole bar.
        let swell = SCNAction.scale(to: 1.018, duration: 0.07)
        swell.timingMode = .easeOut
        let settle = SCNAction.scale(to: 1, duration: 0.3)
        settle.timingMode = .easeInEaseOut
        root.runAction(.sequence([.wait(duration: 0.75), swell, settle]))

        for offset: CGFloat in [-1.1, 1.1] {
            let foot = SCNNode(geometry: SCNBox(width: 0.18, height: 0.03, length: 0.3, chamferRadius: 0.01))
            foot.geometry?.firstMaterial = material(NSColor(white: 0.04, alpha: 1), roughness: 0.95)
            foot.position = SCNVector3(offset, -0.165, 0)
            root.addChildNode(foot)
        }
        return wrapped(root)
    }

    // MARK: Marshall Major IV

    /// On-ear and foldable, shown at rest as it sits on a desk: compact and
    /// round, the band the top of a circle and the boxy cups, leaning in
    /// until their cushions meet, the bottom of it. Each cup hangs in a wire
    /// yoke from a block at the band's end. Pebbled black vinyl, a smooth
    /// inset panel on each cup, the brass knob on the right. It arrives
    /// folded, swings its cups down into place, then the knob is pressed and
    /// the light blinks as if pairing.
    private static func marshallMajor() -> SCNNode {
        let vinyl = material(NSColor(white: 0.075, alpha: 1), roughness: 0.6)
        vinyl.normal.contents = DeviceTextures.vinylGrain
        vinyl.normal.intensity = 0.7
        vinyl.normal.wrapS = .repeat
        vinyl.normal.wrapT = .repeat
        vinyl.normal.contentsTransform = SCNMatrix4MakeScale(6, 6, 1)
        let parts = MajorParts(
            vinyl: vinyl,
            smooth: material(NSColor(white: 0.055, alpha: 1), roughness: 0.4, clearCoat: 0.3),
            frame: material(NSColor(white: 0.04, alpha: 1), roughness: 0.3, clearCoat: 0.7),
            leather: material(NSColor(white: 0.085, alpha: 1), roughness: 0.45, clearCoat: 0.2),
            steel: material(NSColor(white: 0.32, alpha: 1), metalness: 1, roughness: 0.3),
            wire: material(NSColor(white: 0.13, alpha: 1), metalness: 1, roughness: 0.35),
            brass: material(NSColor(red: 0.84, green: 0.66, blue: 0.38, alpha: 1), metalness: 1, roughness: 0.24),
            seam: material(NSColor(white: 0.015, alpha: 1), roughness: 0.85)
        )
        let root = SCNNode()
        // Solved together: the cup panels lie on the band's outer circle
        // (0.42), leaning just enough for the cushions to meet at the bottom.
        // The band runs on 0.2 rad past level; each cup's pivot sits where the
        // yoke's legs reach, inward of and below the fold.
        let radius: CGFloat = 0.397
        let bandEnd: CGFloat = -0.2
        let lean: CGFloat = 0.836
        let pivot = SCNVector3(-0.119, -0.17, 0)

        root.addChildNode(SCNNode(geometry: shape(arch(radius: radius, thickness: 0.046, from: bandEnd),
                                                  depth: 0.1, chamfer: 0.018, parts.vinyl)))
        // Piping along both edges, and the softer pad under the crown. Matte:
        // in gloss the piping caught the studio light as a white hoop side-on.
        for edge: CGFloat in [-1, 1] {
            let piping = SCNNode(geometry: shape(arch(radius: radius, thickness: 0.052, from: bandEnd),
                                                 depth: 0.007, chamfer: 0.003, parts.leather))
            piping.position.z = 0.047 * edge
            root.addChildNode(piping)
        }
        root.addChildNode(SCNNode(geometry: shape(arch(radius: radius - 0.04, thickness: 0.034, from: 0.38),
                                                  depth: 0.074, chamfer: 0.016, parts.leather)))

        for side: CGFloat in [-1, 1] {
            // Each end of the band, turned to run on along its curve.
            let end = SCNNode()
            end.position = SCNVector3(side * radius * cos(bandEnd), radius * sin(bandEnd), 0)
            end.eulerAngles.z = bandEnd * side
            end.addChildNode(majorHinge(side: side, parts: parts))

            let fold = SCNNode()
            fold.position.y = -0.035
            let mirrored = SCNVector3(pivot.x * side, pivot.y, 0)
            fold.addChildNode(majorYoke(to: mirrored, parts: parts))
            // The cup turns in the yoke, from the band's angle to its own lean.
            let swing = SCNNode()
            swing.position = mirrored
            swing.eulerAngles.z = -(lean + bandEnd) * side
            swing.addChildNode(majorCup(side: side, parts: parts))
            fold.addChildNode(swing)
            end.addChildNode(fold)
            root.addChildNode(end)

            // Folded by the first action, not here: the scene sizes its shadow
            // from the bounding box, which must be the headset at rest. The
            // overshoot swings outward, so the cushions never press through.
            let folded = SCNAction.rotateTo(x: 0, y: 0, z: -1.35 * side, duration: 0)
            let unfold = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.6)
            unfold.timingFunction = { t in 1 + 2.4 * pow(t - 1, 3) + 1.4 * pow(t - 1, 2) }
            fold.runAction(.sequence([folded, .wait(duration: side < 0 ? 0.25 : 0.35), unfold]))
        }
        // Centred: the band's top is 0.42 up, the cups' feet 0.45 down.
        root.position.y = 0.016
        return wrapped(root)
    }

    private struct MajorParts {
        let vinyl, smooth, frame, leather, steel, wire, brass, seam: SCNMaterial
    }

    /// The block that caps one end of the band: a steel ferrule where the
    /// band goes in, the fold pin through it and a screw on its outer face.
    private static func majorHinge(side: CGFloat, parts: MajorParts) -> SCNNode {
        let hinge = SCNNode()
        let block = SCNNode(geometry: SCNBox(width: 0.066, height: 0.06, length: 0.11, chamferRadius: 0.014))
        block.geometry?.firstMaterial = parts.vinyl
        block.position.y = -0.025
        hinge.addChildNode(block)
        let ferrule = SCNNode(geometry: SCNBox(width: 0.056, height: 0.012, length: 0.106, chamferRadius: 0.004))
        ferrule.geometry?.firstMaterial = parts.steel
        ferrule.position.y = 0.004
        hinge.addChildNode(ferrule)
        let pin = SCNNode(geometry: SCNCylinder(radius: 0.013, height: 0.114))
        pin.geometry?.firstMaterial = parts.frame
        pin.eulerAngles.x = .pi / 2
        pin.position.y = -0.035
        hinge.addChildNode(pin)
        let screw = SCNNode(geometry: SCNCylinder(radius: 0.009, height: 0.004))
        screw.geometry?.firstMaterial = parts.frame
        screw.eulerAngles.z = .pi / 2
        screw.position = SCNVector3(0.033 * side, -0.022, 0)
        hinge.addChildNode(screw)
        return hinge
    }

    /// The wire yoke: two rods out of the block that spread to clear the cup,
    /// then run down to pivots on its front and back, capped there.
    private static func majorYoke(to pivot: SCNVector3, parts: MajorParts) -> SCNNode {
        let yoke = SCNNode()
        for face: Float in [-1, 1] {
            let path = rounded([
                SIMD3(0, 0.03, 0.03 * face),
                SIMD3(0, -0.06, 0.03 * face),
                SIMD3(0, -0.06, 0.215 * face),
                SIMD3(Float(pivot.x), Float(pivot.y), 0.215 * face),
            ], radius: 0.028)
            yoke.addChildNode(tube(path, radius: 0.0065, parts.wire))

            let cap = SCNCylinder(radius: 0.024, height: 0.014)
            cap.radialSegmentCount = 64
            let capNode = SCNNode(geometry: cap)
            capNode.geometry?.firstMaterial = parts.frame
            capNode.eulerAngles.x = .pi / 2
            capNode.position = SCNVector3(pivot.x, pivot.y, CGFloat(0.209 * face))
            yoke.addChildNode(capNode)
            let bolt = SCNNode(geometry: SCNCylinder(radius: 0.009, height: 0.018))
            bolt.geometry?.firstMaterial = parts.steel
            bolt.eulerAngles.x = .pi / 2
            bolt.position = capNode.position
            yoke.addChildNode(bolt)
        }
        return yoke
    }

    /// One cup, its outer face toward `side`, centred on its pivots: a grained
    /// shell, the smooth inset panel, a square cushion round the speaker
    /// cloth, and on the right the knob and its light.
    private static func majorCup(side: CGFloat, parts: MajorParts) -> SCNNode {
        let cup = SCNNode()
        // Shapes extrude along their own z; a quarter turn points that ear to ear.
        func across(_ outline: NSBezierPath, depth: CGFloat, chamfer: CGFloat, _ body: SCNMaterial, at x: CGFloat) {
            let node = SCNNode(geometry: shape(outline, depth: depth, chamfer: chamfer, body))
            node.eulerAngles.y = .pi / 2
            node.position.x = x * side
            cup.addChildNode(node)
        }
        across(roundedRect(0.4, 0.42, corner: 0.09), depth: 0.13, chamfer: 0.03, parts.vinyl, at: 0)
        // The parting line between the shell's two halves.
        across(roundedRect(0.404, 0.424, corner: 0.092, hole: 0.008), depth: 0.004, chamfer: 0.0015, parts.seam, at: -0.02)
        // The panel sits in a shallow groove, proud of it.
        across(roundedRect(0.334, 0.354, corner: 0.085, hole: 0.008), depth: 0.01, chamfer: 0.002, parts.seam, at: 0.064)
        across(roundedRect(0.32, 0.34, corner: 0.078), depth: 0.014, chamfer: 0.006, parts.smooth, at: 0.068)
        across(roundedRect(0.4, 0.42, corner: 0.1, hole: 0.1, innerCorner: 0.075), depth: 0.075, chamfer: 0.034,
               parts.leather, at: -0.1025)
        // The stitched seam round the cushion's widest point.
        across(roundedRect(0.406, 0.426, corner: 0.103, hole: 0.01), depth: 0.004, chamfer: 0.0015, parts.seam, at: -0.1025)

        cup.addChildNode(majorScript(side: side))

        // Sits back inside the cushion, as the driver cover does.
        let clothShape = SCNPlane(width: 0.22, height: 0.24)
        clothShape.cornerRadius = 0.075
        let cloth = SCNNode(geometry: clothShape)
        let fabric = material(DeviceTextures.perforation, roughness: 0.9)
        fabric.diffuse.wrapS = .repeat
        fabric.diffuse.wrapT = .repeat
        fabric.diffuse.contentsTransform = SCNMatrix4MakeScale(24, 26, 1)
        fabric.isDoubleSided = true
        cloth.geometry?.firstMaterial = fabric
        cloth.eulerAngles.y = -.pi / 2 * side
        cloth.position.x = -0.085 * side
        cup.addChildNode(cloth)

        if side > 0 {
            majorControls(on: cup, parts: parts)
        } else {
            majorSocket(on: cup, parts: parts)
        }
        return cup
    }

    /// The right cup's knob, status light and USB-C port.
    private static func majorControls(on cup: SCNNode, parts: MajorParts) {
        let knob = majorKnob(parts: parts)
        knob.position = SCNVector3(0.075, -0.115, -0.1)
        cup.addChildNode(knob)
        // Pressed to power on, just after the cups lock open.
        let push = SCNAction.moveBy(x: -0.006, y: 0, z: 0, duration: 0.07)
        let release = SCNAction.moveBy(x: 0.006, y: 0, z: 0, duration: 0.16)
        release.timingMode = .easeOut
        knob.runAction(.sequence([.wait(duration: 1.0), push, release]))

        let led = SCNNode(geometry: SCNSphere(radius: 0.0065))
        led.geometry?.firstMaterial = unlit(NSColor(white: 1, alpha: 1))
        led.position = SCNVector3(0.076, -0.045, -0.1)
        led.opacity = 0
        let blink = SCNAction.sequence([.fadeIn(duration: 0.06), .wait(duration: 0.14), .fadeOut(duration: 0.1), .wait(duration: 0.16)])
        led.runAction(.sequence([.wait(duration: 1.1), .repeat(blink, count: 3), .fadeOpacity(to: 0.7, duration: 0.3)]))
        cup.addChildNode(led)

        let surround = SCNNode(geometry: SCNCapsule(capRadius: 0.0115, height: 0.04))
        surround.geometry?.firstMaterial = parts.steel
        surround.eulerAngles.x = .pi / 2
        surround.position = SCNVector3(0, -0.2075, 0.03)
        cup.addChildNode(surround)
        let usb = SCNNode(geometry: SCNCapsule(capRadius: 0.0085, height: 0.034))
        usb.geometry?.firstMaterial = unlit(NSColor(white: 0.02, alpha: 1))
        usb.eulerAngles.x = .pi / 2
        usb.position = SCNVector3(0, -0.2085, 0.03)
        cup.addChildNode(usb)
    }

    /// The left cup's 3.5 mm socket in its brass ring, and the call mic beside it.
    private static func majorSocket(on cup: SCNNode, parts: MajorParts) {
        let hole = unlit(NSColor(white: 0.02, alpha: 1))
        let collar = SCNCylinder(radius: 0.017, height: 0.01)
        collar.radialSegmentCount = 64
        let ring = SCNNode(geometry: collar)
        ring.geometry?.firstMaterial = parts.brass
        ring.position = SCNVector3(0, -0.21, 0.03)
        cup.addChildNode(ring)
        let jack = SCNNode(geometry: SCNCylinder(radius: 0.009, height: 0.012))
        jack.geometry?.firstMaterial = hole
        jack.position = SCNVector3(0, -0.2105, 0.03)
        cup.addChildNode(jack)
        let mic = SCNNode(geometry: SCNSphere(radius: 0.0045))
        mic.geometry?.firstMaterial = hole
        mic.position = SCNVector3(0, -0.209, -0.04)
        cup.addChildNode(mic)
    }

    /// The white script across a cup's panel. Unlit, like the OnePlus
    /// lettering: lit white went grey against the vinyl. The quarter turn
    /// toward `side` keeps it reading left to right on both cups.
    private static func majorScript(side: CGFloat) -> SCNNode {
        let lettering = unlit(DeviceTextures.marshallScript)
        lettering.transparencyMode = .aOne
        let script = SCNNode(geometry: SCNPlane(width: 0.27, height: 0.093))
        script.geometry?.firstMaterial = lettering
        script.eulerAngles.y = .pi / 2 * side
        script.position = SCNVector3(0.0755 * side, 0.03, 0)
        return script
    }

    /// The brass joystick: a knurled barrel on a dark collar, its face polished.
    private static func majorKnob(parts: MajorParts) -> SCNNode {
        let knob = SCNNode()
        func axial(_ radius: CGFloat, _ height: CGFloat, _ body: SCNMaterial, at x: CGFloat) {
            let barrel = SCNCylinder(radius: radius, height: height)
            barrel.radialSegmentCount = 72
            let node = SCNNode(geometry: barrel)
            node.geometry?.firstMaterial = body
            node.eulerAngles.z = .pi / 2
            node.position.x = x
            knob.addChildNode(node)
        }
        axial(0.043, 0.008, parts.frame, at: 0.002)
        axial(0.034, 0.03, parts.brass, at: 0.019)
        axial(0.029, 0.004, material(NSColor(red: 0.9, green: 0.74, blue: 0.46, alpha: 1), metalness: 1, roughness: 0.12), at: 0.035)
        let ridge = SCNBox(width: 0.026, height: 0.005, length: 0.005, chamferRadius: 0.001)
        ridge.firstMaterial = parts.brass
        for step in 0..<32 {
            let angle = CGFloat(step) / 32 * 2 * .pi
            let groove = SCNNode(geometry: ridge)
            groove.position = SCNVector3(0.019, 0.034 * cos(angle), 0.034 * sin(angle))
            groove.eulerAngles.x = angle
            knob.addChildNode(groove)
        }
        return knob
    }

    /// The headband's side profile: a circular strip `thickness` thick,
    /// from `from` radians (below level when negative) over the crown to
    /// the mirror angle on the other side.
    private static func arch(radius: CGFloat, thickness: CGFloat, from: CGFloat) -> NSBezierPath {
        let steps = 160
        func point(_ i: Int, _ offset: CGFloat) -> NSPoint {
            let angle = from + (CGFloat.pi - 2 * from) * CGFloat(i) / CGFloat(steps)
            return NSPoint(x: (radius + offset) * cos(angle), y: (radius + offset) * sin(angle))
        }
        let path = NSBezierPath()
        path.move(to: point(0, thickness / 2))
        (1...steps).forEach { path.line(to: point($0, thickness / 2)) }
        (0...steps).reversed().forEach { path.line(to: point($0, -thickness / 2)) }
        path.close()
        return path
    }

    /// A rounded rectangle centred on the origin; `hole` cuts it into a ring
    /// that wide, its opening rounded by `innerCorner` if given.
    private static func roundedRect(_ width: CGFloat, _ height: CGFloat, corner: CGFloat, hole: CGFloat = 0,
                                    innerCorner: CGFloat? = nil) -> NSBezierPath {
        let rect = NSRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let path = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
        if hole > 0 {
            let inner = innerCorner ?? corner - hole * 0.6
            path.append(NSBezierPath(roundedRect: rect.insetBy(dx: hole, dy: hole), xRadius: inner, yRadius: inner).reversed)
        }
        return path
    }

    /// A polyline with each inner corner swapped for a curve `radius` long
    /// either side of it, sampled finely enough for a tube to look bent.
    private static func rounded(_ corners: [SIMD3<Float>], radius: Float) -> [SIMD3<Float>] {
        guard corners.count > 2 else { return corners }
        var points = [corners[0]]
        for index in 1..<(corners.count - 1) {
            let (before, corner, after) = (corners[index - 1], corners[index], corners[index + 1])
            let start = corner + simd_normalize(before - corner) * min(radius, simd_distance(before, corner) / 2)
            let finish = corner + simd_normalize(after - corner) * min(radius, simd_distance(after, corner) / 2)
            for step in 0...8 {
                let t = Float(step) / 8
                points.append((1 - t) * (1 - t) * start + 2 * (1 - t) * t * corner + t * t * finish)
            }
        }
        points.append(corners[corners.count - 1])
        return points
    }

    /// A round rod along `points`: a cylinder per segment and a ball at each joint.
    private static func tube(_ points: [SIMD3<Float>], radius: CGFloat, _ body: SCNMaterial) -> SCNNode {
        let rod = SCNNode()
        for (start, finish) in zip(points, points.dropFirst()) where simd_distance(start, finish) > 0.0001 {
            let segment = SCNCylinder(radius: radius, height: CGFloat(simd_distance(start, finish)))
            segment.radialSegmentCount = 24
            segment.firstMaterial = body
            let node = SCNNode(geometry: segment)
            node.simdPosition = (start + finish) / 2
            node.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(finish - start))
            rod.addChildNode(node)
        }
        let joint = SCNSphere(radius: radius)
        joint.segmentCount = 16
        joint.firstMaterial = body
        for point in points.dropFirst().dropLast() {
            let node = SCNNode(geometry: joint)
            node.simdPosition = point
            rod.addChildNode(node)
        }
        return rod
    }

    /// Extrudes a profile with its edges rolled round, not cut flat. Both
    /// flatnesses are fine enough that corners and edges render smooth.
    private static func shape(_ path: NSBezierPath, depth: CGFloat, chamfer: CGFloat, _ body: SCNMaterial) -> SCNShape {
        path.flatness = 0.0008
        let shape = SCNShape(path: path, extrusionDepth: depth)
        shape.chamferRadius = chamfer
        let round = NSBezierPath()
        round.move(to: NSPoint(x: 0, y: 1))
        round.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
        round.flatness = 0.01
        shape.chamferProfile = round
        shape.firstMaterial = body
        return shape
    }

    // MARK: Shared parts

    /// Lets the root keep its own turning while the model inside it can be
    /// offset to the visual centre.
    private static func wrapped(_ node: SCNNode) -> SCNNode {
        let holder = SCNNode()
        holder.addChildNode(node)
        return holder
    }

    /// Rises out of the opened case, one bud after the other, then floats.
    private static func liftOut(_ bud: SCNNode, to place: SCNVector3, from caseY: CGFloat, order: Int) {
        bud.position = SCNVector3(place.x * 0.35, caseY, 0)
        bud.scale = SCNVector3(0.6, 0.6, 0.6)
        bud.opacity = 0
        let rise = SCNAction.move(to: place, duration: 0.75)
        rise.timingFunction = { t in 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2) }
        let grow = SCNAction.scale(to: 1, duration: 0.5)
        grow.timingMode = .easeOut
        let float = SCNAction.moveBy(x: 0, y: 0.035, z: 0, duration: 1.2)
        float.timingMode = .easeInEaseOut
        bud.runAction(.sequence([
            .wait(duration: 0.55 + Double(order) * 0.2),
            .group([rise, grow, .fadeIn(duration: 0.2)]),
            .wait(duration: Double(order) * 0.6),
            .repeatForever(.sequence([float, float.reversed()])),
        ]))
    }

    /// A two-part case split at `seam` (height above centre). The lid hangs
    /// on a hinge at the back and swings open as the case arrives.
    private static func earCase(size: SCNVector3, chamfer: CGFloat, body: SCNMaterial, seam: CGFloat) -> SCNNode {
        let (width, height, depth) = (size.x, size.y, size.z)
        let shell = SCNNode()
        let baseHeight = height / 2 + seam
        let lidHeight = height / 2 - seam

        // Chamfering each half rounds the edges at the seam too, which reads as the real parting line.
        let base = SCNNode(geometry: SCNBox(width: width, height: baseHeight, length: depth,
                                            chamferRadius: min(chamfer, baseHeight / 2)))
        base.geometry?.firstMaterial = body
        base.position.y = -height / 2 + baseHeight / 2
        shell.addChildNode(base)

        let hinge = SCNNode()
        hinge.position = SCNVector3(0, seam, -depth / 2)
        let lid = SCNNode(geometry: SCNBox(width: width, height: lidHeight, length: depth,
                                           chamferRadius: min(chamfer, lidHeight / 2)))
        lid.name = "lid"
        lid.geometry?.firstMaterial = body
        lid.position = SCNVector3(0, lidHeight / 2 + 0.004, depth / 2)
        hinge.addChildNode(lid)
        shell.addChildNode(hinge)

        // The dark bud wells, seen once the lid is up.
        let well = SCNNode(geometry: SCNPlane(width: width * 0.78, height: depth * 0.62))
        well.geometry?.firstMaterial = material(NSColor(white: 0.06, alpha: 1), roughness: 0.9)
        well.eulerAngles.x = -.pi / 2
        well.position.y = seam + 0.002
        shell.addChildNode(well)

        let open = SCNAction.rotateTo(x: -1.75, y: 0, z: 0, duration: 0.55)
        // Snaps past the detent, then eases back onto it like a magnet-held lid.
        open.timingFunction = { t in 1 + 2.6 * pow(t - 1, 3) + 1.6 * pow(t - 1, 2) }
        hinge.runAction(.sequence([.wait(duration: 0.3), open]))

        let led = SCNNode(geometry: SCNSphere(radius: 0.016))
        led.geometry?.firstMaterial = unlit(NSColor(red: 0.45, green: 1, blue: 0.55, alpha: 1))
        // Mid-height on the base's flat front, so it stays put as the lid lifts.
        led.position = SCNVector3(0, -height / 2 + baseHeight / 2, depth / 2 + 0.003)
        // Breathes like a case that has just been opened.
        let dim = SCNAction.fadeOpacity(to: 0.35, duration: 1)
        dim.timingMode = .easeInEaseOut
        let lit = SCNAction.fadeOpacity(to: 1, duration: 1)
        lit.timingMode = .easeInEaseOut
        led.runAction(.repeatForever(.sequence([dim, lit])))
        shell.addChildNode(led)
        return shell
    }

    private struct Stem {
        let length: CGFloat
        /// Front-to-back squash: 1 is round, lower is a flat blade.
        let flatten: CGFloat
        /// Bottom radius as a share of the top: stems narrow toward the mic.
        let taper: CGFloat
        /// The stem's foot, dark for a microphone mesh.
        let cap: SCNMaterial
        /// A touch strip down the front, if the bud has one.
        let strip: SCNMaterial?
    }

    /// A stemmed earbud seen side-on: the stem drops from a rounded head
    /// whose silicone tip points toward the other bud (`side` is -1 left, 1 right).
    private static func earbud(side: CGFloat, shell: SCNMaterial, tip: SCNMaterial, stem: Stem) -> SCNNode {
        let bud = SCNNode()
        let inward = -side
        let top: CGFloat = 0.055
        let bottom = top * stem.taper

        let blade = SCNNode()
        blade.scale = SCNVector3(1, 1, stem.flatten)
        let shaft = SCNNode(geometry: SCNCone(topRadius: top, bottomRadius: bottom, height: stem.length))
        shaft.geometry?.firstMaterial = shell
        shaft.position.y = -stem.length / 2 + 0.06
        blade.addChildNode(shaft)
        let foot = SCNNode(geometry: SCNSphere(radius: bottom))
        foot.geometry?.firstMaterial = stem.cap
        foot.position.y = -stem.length + 0.06
        blade.addChildNode(foot)
        if let strip = stem.strip {
            let press = SCNNode(geometry: SCNCapsule(capRadius: 0.012, height: stem.length * 0.35))
            press.geometry?.firstMaterial = strip
            press.position = SCNVector3(0, -stem.length * 0.35, (top + bottom) / 2 - 0.004)
            blade.addChildNode(press)
        }
        bud.addChildNode(blade)

        let head = SCNNode(geometry: SCNSphere(radius: 0.12))
        head.geometry?.firstMaterial = shell
        head.scale = SCNVector3(1.2, 0.92, 1)
        head.position = SCNVector3(0.05 * inward, 0.07, 0)
        bud.addChildNode(head)

        let nozzle = SCNNode(geometry: SCNCylinder(radius: 0.045, height: 0.08))
        nozzle.geometry?.firstMaterial = shell
        nozzle.eulerAngles.z = .pi / 2
        nozzle.position = SCNVector3(0.18 * inward, 0.06, 0.01)
        bud.addChildNode(nozzle)

        let ear = SCNNode(geometry: SCNSphere(radius: 0.085))
        ear.geometry?.firstMaterial = tip
        ear.scale = SCNVector3(0.62, 1, 1)
        ear.position = SCNVector3(0.23 * inward, 0.06, 0.01)
        bud.addChildNode(ear)

        let dark = material(NSColor(white: 0.05, alpha: 1), roughness: 0.8)
        let slot = SCNNode(geometry: SCNCapsule(capRadius: 0.012, height: 0.1))
        slot.geometry?.firstMaterial = dark
        slot.eulerAngles.z = .pi / 2
        slot.position = SCNVector3(0.06 * inward, 0.172, 0)
        bud.addChildNode(slot)

        // The in-ear sensor on the face of the head.
        let sensor = SCNNode(geometry: SCNSphere(radius: 0.018))
        sensor.geometry?.firstMaterial = dark
        sensor.position = SCNVector3(0.08 * inward, 0.04, 0.105)
        bud.addChildNode(sensor)

        bud.eulerAngles.z = 0.12 * side
        return bud
    }

    private static func material(_ color: Any, metalness: CGFloat = 0, roughness: CGFloat,
                                 clearCoat: CGFloat = 0) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = metalness
        material.roughness.contents = roughness
        // A lacquer layer over the base colour: how glossy plastic actually catches light.
        material.clearCoat.contents = clearCoat
        material.clearCoatRoughness.contents = 0.05
        return material
    }

    /// The perforated mic mesh at a stem's foot.
    private static func meshGrille(_ tint: NSColor) -> SCNMaterial {
        let grille = material(DeviceTextures.perforation, metalness: 0.6, roughness: 0.5)
        grille.multiply.contents = tint
        grille.diffuse.wrapS = .repeat
        grille.diffuse.wrapT = .repeat
        grille.diffuse.contentsTransform = SCNMatrix4MakeScale(6, 6, 1)
        return grille
    }

    private static func unlit(_ contents: Any) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = contents
        return material
    }
}
