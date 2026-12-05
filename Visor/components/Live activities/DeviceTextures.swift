import AppKit

/// Textures drawn in code for the device models, so nothing ships as an image.
enum DeviceTextures {
    /// A dim room with two soft boxes: it is what the glossy parts reflect,
    /// and without it physically based materials render flat grey.
    static let studio: NSImage = {
        let size = NSSize(width: 512, height: 256)
        return NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(white: 0.3, alpha: 1), NSColor(white: 0.6, alpha: 1)])?
                .draw(in: rect, angle: 90)
            NSColor(white: 1, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: NSRect(x: 60, y: 150, width: 120, height: 70), xRadius: 18, yRadius: 18).fill()
            // A thin band for the chrome to catch as it turns.
            NSColor(white: 1, alpha: 0.9).setFill()
            NSRect(x: 0, y: 128, width: 512, height: 6).fill()
            NSColor(white: 0.8, alpha: 0.8).setFill()
            NSBezierPath(roundedRect: NSRect(x: 330, y: 120, width: 90, height: 100), xRadius: 18, yRadius: 18).fill()
            return true
        }
    }()

    /// A dark oval fading to nothing, drawn flat under the model.
    static let contactShadow: NSImage = {
        NSImage(size: NSSize(width: 256, height: 128), flipped: false) { rect in
            NSGradient(colors: [NSColor(white: 0, alpha: 0.9), NSColor(white: 0, alpha: 0)])?
                .draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
            return true
        }
    }()

    static let perforation: NSImage = {
        NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor(white: 0.16, alpha: 1).setFill()
            rect.fill()
            NSColor(white: 0.04, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 4, height: 4)).fill()
            return true
        }
    }()

    /// The headset's pebbled vinyl as a normal map: small domes scattered
    /// from a fixed seed, so every launch draws the same grain. It tiles,
    /// because the domes wrap round the edges.
    static let vinylGrain: NSImage = {
        let size = 256
        var height = [Float](repeating: 0, count: size * size)
        var seed: UInt32 = 0x9E37_79B9
        func random() -> Float {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed >> 8) / Float(1 << 24)
        }
        for _ in 0..<5600 {
            let (column, row, radius) = (Int(random() * Float(size)), Int(random() * Float(size)), 1.4 + random() * 2.4)
            for down in -4...4 {
                for across in -4...4 {
                    let reach = Float(across * across + down * down) / (radius * radius)
                    guard reach < 1 else { continue }
                    let index = (row + down + size) % size * size + (column + across + size) % size
                    height[index] = max(height[index], (1 - reach).squareRoot())
                }
            }
        }
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                            samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return NSImage() }
        func at(_ x: Int, _ y: Int) -> Float { height[(y + size) % size * size + (x + size) % size] }
        for y in 0..<size {
            for x in 0..<size {
                let (slopeX, slopeY) = ((at(x - 1, y) - at(x + 1, y)) * 0.6, (at(x, y - 1) - at(x, y + 1)) * 0.6)
                let length = (slopeX * slopeX + slopeY * slopeY + 1).squareRoot()
                var pixel = [slopeX, slopeY, 1].map { Int(($0 / length * 0.5 + 0.5) * 255) }
                bitmap.setPixel(&pixel, atX: x, y: y)
            }
        }
        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(bitmap)
        return image
    }()

    /// The white script across each headset cup. Snell Roundhand ships with
    /// macOS and is the nearest bold script to the real badge.
    static let marshallScript: NSImage = {
        NSImage(size: NSSize(width: 1040, height: 360), flipped: false) { rect in
            let font = NSFont(name: "SnellRoundhand-Black", size: 256)
                ?? NSFontManager.shared.convert(.systemFont(ofSize: 232, weight: .bold), toHaveTrait: .italicFontMask)
            let text = NSAttributedString(string: "Marshall", attributes: [
                .font: font,
                .foregroundColor: NSColor(white: 0.95, alpha: 1),
            ])
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
    }()

    /// Futura stands in for the brand's geometric face, as in the notch title.
    static let oneplusLogo: NSImage = {
        NSImage(size: NSSize(width: 800, height: 120), flipped: false) { rect in
            let text = NSAttributedString(string: "ONEPLUS", attributes: [
                .font: NSFont(name: "Futura-Medium", size: 84) ?? NSFont.systemFont(ofSize: 80, weight: .medium),
                .foregroundColor: NSColor(white: 0.94, alpha: 1),
                .kern: 16,
            ])
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
    }()

    /// White heavy condensed capitals on the orange block, as on the grille.
    static let jblBadge: NSImage = {
        NSImage(size: NSSize(width: 320, height: 120), flipped: false) { rect in
            NSColor(red: 1, green: 0.4, blue: 0.05, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12).fill()
            let text = NSAttributedString(string: "JBL", attributes: [
                .font: NSFont(name: "HelveticaNeue-CondensedBlack", size: 104) ?? NSFont.systemFont(ofSize: 92, weight: .black),
                .foregroundColor: NSColor.white,
            ])
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
    }()

    /// A control's SF Symbol in light grey on clear, for the soundbar's buttons.
    static func symbol(_ name: String) -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            let config = NSImage.SymbolConfiguration(pointSize: 40, weight: .semibold)
                .applying(.init(paletteColors: [NSColor(white: 0.85, alpha: 1)]))
            guard let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return false }
            let size = glyph.size
            glyph.draw(in: NSRect(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2,
                                  width: size.width, height: size.height))
            return true
        }
    }
}
