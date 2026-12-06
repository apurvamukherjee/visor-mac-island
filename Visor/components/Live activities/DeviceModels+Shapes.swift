//
//  DeviceModels+Shapes.swift
//  Visor
//

import AppKit
import SceneKit

extension DeviceModels {
    // MARK: Shapes for the models built from surfaces

    /// A band `thickness` wide along `line`, as a closed outline for `shape`.
    static func strip(_ line: [CGPoint], thickness: CGFloat) -> NSBezierPath {
        var (upper, lower) = ([CGPoint](), [CGPoint]())
        for (index, point) in line.enumerated() {
            let (before, after) = (line[max(index - 1, 0)], line[min(index + 1, line.count - 1)])
            let length = max(hypot(after.x - before.x, after.y - before.y), 0.000_001)
            let offset = CGPoint(x: -(after.y - before.y) / length * thickness / 2, y: (after.x - before.x) / length * thickness / 2)
            upper.append(CGPoint(x: point.x + offset.x, y: point.y + offset.y))
            lower.append(CGPoint(x: point.x - offset.x, y: point.y - offset.y))
        }
        let path = NSBezierPath()
        path.move(to: upper[0])
        upper.dropFirst().forEach { path.line(to: $0) }
        lower.reversed().forEach { path.line(to: $0) }
        path.close()
        return path
    }

    /// Turns `node` so its +z faces `facing` and its +y leans toward `up`.
    static func place(_ node: SCNNode, at point: SIMD3<Float>, facing: SIMD3<Float>, up: SIMD3<Float>) {
        let normal = simd_normalize(facing)
        let upright = simd_normalize(up - simd_dot(up, normal) * normal)
        node.simdOrientation = simd_quatf(simd_float3x3(columns: (simd_cross(upright, normal), upright, normal)))
        node.simdPosition = point
    }

    /// `node`, placed as `place` does.
    static func placed(_ node: SCNNode, at point: SIMD3<Float>, facing: SIMD3<Float>, up: SIMD3<Float>) -> SCNNode {
        place(node, at: point, facing: facing, up: up)
        return node
    }

    static func part(_ geometry: SCNGeometry, at point: SIMD3<Float>, facing: SIMD3<Float>, up: SIMD3<Float>,
                     material: SCNMaterial? = nil) -> SCNNode {
        let node = SCNNode(geometry: geometry)
        if let material { node.geometry?.firstMaterial = material }
        place(node, at: point, facing: facing, up: up)
        return node
    }

    static func decal(_ image: NSImage, size: CGSize, at point: SIMD3<Float>, facing: SIMD3<Float>,
                      up: SIMD3<Float>) -> SCNNode {
        let print = unlit(image)
        print.transparencyMode = .aOne
        let plane = SCNPlane(width: size.width, height: size.height)
        plane.firstMaterial = print
        return part(plane, at: point, facing: facing, up: up)
    }

    /// A smooth closed surface through `rings` of `around` points each, its
    /// normals taken from the neighbouring points, facing out for rings that
    /// run from top toward the back and advance outward.
    static func loft(rings: Int, around: Int, _ point: (Int, Int) -> SIMD3<Float>) -> SCNGeometry {
        let grid = (0...rings).map { ring in (0..<around).map { point(ring, $0) } }
        var normals: [SCNVector3] = []
        for ring in 0...rings {
            for step in 0..<around {
                let across = grid[ring][(step + 1) % around] - grid[ring][(step + around - 1) % around]
                let along = grid[min(ring + 1, rings)][step] - grid[max(ring - 1, 0)][step]
                normals.append(SCNVector3(simd_normalize(simd_cross(along, across))))
            }
        }
        var indices: [UInt32] = []
        for ring in 0..<rings {
            for step in 0..<around {
                let (here, next) = (UInt32(ring * around + step), UInt32(ring * around + (step + 1) % around))
                let (above, aboveNext) = (here + UInt32(around), next + UInt32(around))
                indices += [here, above, next, next, above, aboveNext]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: grid.flatMap { $0 }.map { SCNVector3($0) }),
                                     SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    /// An open patch through a grid of points, textured across it, facing the
    /// side the rows-then-columns order turns toward.
    static func sheet(rows: Int, columns: Int, _ point: (Int, Int) -> SIMD3<Float>) -> SCNGeometry {
        let grid = (0...rows).map { row in (0...columns).map { point(row, $0) } }
        var (normals, coordinates) = ([SCNVector3](), [CGPoint]())
        for row in 0...rows {
            for column in 0...columns {
                let across = grid[row][min(column + 1, columns)] - grid[row][max(column - 1, 0)]
                let along = grid[min(row + 1, rows)][column] - grid[max(row - 1, 0)][column]
                normals.append(SCNVector3(simd_normalize(simd_cross(along, across))))
                coordinates.append(CGPoint(x: CGFloat(column) / CGFloat(columns), y: CGFloat(row) / CGFloat(rows)))
            }
        }
        var indices: [UInt32] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let here = UInt32(row * (columns + 1) + column)
                let above = here + UInt32(columns + 1)
                indices += [here, above, here + 1, here + 1, above, above + 1]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: grid.flatMap { $0 }.map { SCNVector3($0) }),
                                     SCNGeometrySource(normals: normals), SCNGeometrySource(textureCoordinates: coordinates)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    /// A flat face filling a ring that runs from top toward the back, facing +x.
    static func fan(around: Int, _ point: (Int) -> SIMD3<Float>) -> SCNGeometry {
        let ring = (0..<around).map(point)
        let centre = ring.reduce(SIMD3<Float>(repeating: 0), +) / Float(around)
        let vertices = [centre] + ring
        var indices: [UInt32] = []
        for step in 0..<around {
            indices += [0, UInt32((step + 1) % around + 1), UInt32(step + 1)]
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices.map { SCNVector3($0) }),
                                     SCNGeometrySource(normals: Array(repeating: SCNVector3(1, 0, 0), count: vertices.count))],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    /// A small control: `shape`'s curve tolerance suits a cup and drew a
    /// button a few millimetres across as an octagon, so it is built twenty
    /// times over size and shrunk back.
    static func fine(_ path: NSBezierPath, depth: CGFloat, chamfer: CGFloat, _ body: SCNMaterial) -> SCNNode {
        path.transform(using: AffineTransform(scaleByX: 20, byY: 20))
        let node = SCNNode(geometry: shape(path, depth: depth * 20, chamfer: chamfer * 20, body))
        node.scale = SCNVector3(0.05, 0.05, 0.05)
        return node
    }
}
