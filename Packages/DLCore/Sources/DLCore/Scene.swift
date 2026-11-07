import CoreGraphics
import Foundation

/// Paints a landscape from a seed: sky for one of four times of day, sun or moon, stars or clouds,
/// ridges that fade into haze with distance, sometimes a lake with reflections, pines on the near
/// ridge, and fine grain. Same seed, same picture. Coordinates have a top-left origin.
enum Scene {
    private struct Palette {
        var skyTop, skyMid, horizon, light, far, near: RGB
        var night: Bool
    }

    struct RGB {
        var r, g, b: Double
        func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
        func color(_ alpha: Double = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: alpha) }
        init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
        init(_ hex: UInt32) { self.init(r: Double(hex >> 16 & 0xFF) / 255, g: Double(hex >> 8 & 0xFF) / 255, b: Double(hex & 0xFF) / 255) }
    }

    private static let palettes: [Palette] = [
        // dawn, day, dusk, night
        Palette(skyTop: RGB(0x2B3A67), skyMid: RGB(0xD9826B), horizon: RGB(0xF4D19B), light: RGB(0xFFEBC2), far: RGB(0x9C88C4), near: RGB(0x2A2745), night: false),
        Palette(skyTop: RGB(0x2F6FC4), skyMid: RGB(0x79AEE6), horizon: RGB(0xDDEBF8), light: RGB(0xFFF7DD), far: RGB(0x98B4D2), near: RGB(0x24402F), night: false),
        Palette(skyTop: RGB(0x1C1A4A), skyMid: RGB(0x8C3A6C), horizon: RGB(0xF2913D), light: RGB(0xFFC47E), far: RGB(0x6E4F8E), near: RGB(0x1B142C), night: false),
        Palette(skyTop: RGB(0x040917), skyMid: RGB(0x122449), horizon: RGB(0x2F4C7D), light: RGB(0xF4F1E2), far: RGB(0x2C3D61), near: RGB(0x0A0F1E), night: true),
    ]

    static func paint(in context: CGContext, rect r: CGRect, seed: UInt64) {
        var rng = SplitMix(seed: seed)
        var p = palettes[Int(rng.next() % UInt64(palettes.count))]
        // Nudge every colour a little so two dusks are not the same dusk.
        let shift = RGB(r: rng.range(-0.05, 0.05), g: rng.range(-0.05, 0.05), b: rng.range(-0.05, 0.05))
        for keyPath in [\Palette.skyTop, \.skyMid, \.horizon, \.far, \.near] {
            let c = p[keyPath: keyPath]
            p[keyPath: keyPath] = RGB(r: min(max(c.r + shift.r, 0), 1), g: min(max(c.g + shift.g, 0), 1), b: min(max(c.b + shift.b, 0), 1))
        }
        let hasLake = rng.unit() < 0.55
        let horizonY = r.minY + r.height * rng.range(0.42, 0.52)
        let lakeTop = r.minY + r.height * rng.range(0.66, 0.74)

        context.saveGState()
        context.clip(to: r)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!

        // Sky.
        let sky = CGGradient(colorsSpace: space, colors: [p.skyTop.color(), p.skyMid.color(), p.horizon.color()] as CFArray, locations: [0, 0.6, 1])!
        context.drawLinearGradient(sky, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: horizonY + r.height * 0.08), options: [.drawsAfterEndLocation])

        // Stars.
        if p.night {
            for _ in 0..<260 {
                let x = r.minX + rng.unit() * r.width, y = r.minY + rng.unit() * (horizonY - r.minY) * 0.95
                let size = rng.range(0.8, 2.6)
                context.setFillColor(RGB(0xFFFFFF).color(rng.range(0.25, 0.95)))
                context.fillEllipse(in: CGRect(x: x, y: y, width: size, height: size))
            }
        }

        // Sun or moon, with a soft glow.
        let sun = CGPoint(x: r.minX + r.width * rng.range(0.2, 0.8), y: r.minY + (horizonY - r.minY) * rng.range(0.25, 0.8))
        let radius = r.width * rng.range(0.035, 0.07)
        let glow = CGGradient(colorsSpace: space, colors: [p.light.color(0.55), p.light.color(0)] as CFArray, locations: [0, 1])!
        context.drawRadialGradient(glow, startCenter: sun, startRadius: radius * 0.8, endCenter: sun, endRadius: radius * 6, options: [])
        context.setFillColor(p.light.color())
        context.fillEllipse(in: CGRect(x: sun.x - radius, y: sun.y - radius, width: radius * 2, height: radius * 2))

        // Clouds: overlapping soft puffs.
        if !p.night || rng.unit() < 0.3 {
            for _ in 0..<Int(rng.range(3, 7)) {
                let cx = r.minX + rng.unit() * r.width, cy = r.minY + (horizonY - r.minY) * rng.range(0.1, 0.75)
                let tint = p.horizon.mix(RGB(0xFFFFFF), 0.5)
                for _ in 0..<Int(rng.range(7, 13)) {
                    let w = r.width * rng.range(0.06, 0.16), h = w * rng.range(0.35, 0.6)
                    let x = cx + rng.range(-1, 1) * r.width * 0.09, y = cy + rng.range(-1, 1) * h * 0.5
                    context.setFillColor(tint.color(rng.range(0.05, 0.13)))
                    context.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
                }
            }
        }

        // Ridges, far to near, each fading into haze at its foot.
        let layers = Int(rng.range(4, 6))
        let groundY = hasLake ? lakeTop : r.maxY
        var nearRidge: [CGPoint] = []
        for i in 0..<layers {
            let t = Double(i) / Double(layers - 1)
            let base = horizonY + (groundY - horizonY) * (0.15 + 0.6 * t)
            let amplitude = r.height * (0.20 - 0.11 * t) * rng.range(0.7, 1.2)
            let ridge = ridgeLine(from: r.minX, to: r.maxX, base: base, amplitude: amplitude, roughness: 0.52 + 0.08 * t, rng: &rng)
            let path = CGMutablePath()
            path.addLines(between: ridge)
            path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            path.closeSubpath()
            let body = p.far.mix(p.near, t)
            let top = body.mix(p.horizon, 0.25 * (1 - t))
            context.saveGState()
            context.addPath(path)
            context.clip()
            let fill = CGGradient(colorsSpace: space, colors: [top.color(), body.color()] as CFArray, locations: [0, 1])!
            context.drawLinearGradient(fill, start: CGPoint(x: r.midX, y: base - amplitude), end: CGPoint(x: r.midX, y: base + r.height * 0.1), options: [.drawsAfterEndLocation])
            context.restoreGState()
            if i < layers - 1 {
                let haze = CGGradient(colorsSpace: space, colors: [p.horizon.color(0), p.horizon.color(0.35)] as CFArray, locations: [0, 1])!
                context.drawLinearGradient(haze, start: CGPoint(x: r.midX, y: base - amplitude * 0.2), end: CGPoint(x: r.midX, y: base + r.height * 0.06), options: [.drawsAfterEndLocation])
            }
            nearRidge = ridge
        }

        // Pines along the near ridge.
        let pine = p.near.mix(RGB(0x000000), 0.35)
        for _ in 0..<Int(rng.range(18, 42)) {
            let point = nearRidge[Int(rng.next() % UInt64(nearRidge.count))]
            let h = r.height * rng.range(0.03, 0.08), w = h * rng.range(0.3, 0.42)
            let y = point.y + h * 0.2
            let tree = CGMutablePath()
            for tier in 0..<3 {
                let top = y - h + Double(tier) * h * 0.25, spread = w * (0.55 + 0.25 * Double(tier))
                tree.move(to: CGPoint(x: point.x, y: top))
                tree.addLine(to: CGPoint(x: point.x + spread, y: top + h * 0.45))
                tree.addLine(to: CGPoint(x: point.x - spread, y: top + h * 0.45))
                tree.closeSubpath()
            }
            tree.addRect(CGRect(x: point.x - w * 0.06, y: y - h * 0.1, width: w * 0.12, height: h * 0.25))
            context.setFillColor(pine.color())
            context.addPath(tree)
            context.fillPath()
        }

        // Lake: sky colours deepening downward, a sun path, the near ridge mirrored, shimmer lines.
        if hasLake {
            let water = CGRect(x: r.minX, y: lakeTop, width: r.width, height: r.maxY - lakeTop)
            context.saveGState()
            context.clip(to: water)
            let deep = CGGradient(colorsSpace: space, colors: [p.horizon.mix(p.skyMid, 0.4).color(), p.skyTop.mix(p.near, 0.5).color()] as CFArray, locations: [0, 1])!
            context.drawLinearGradient(deep, start: CGPoint(x: r.midX, y: lakeTop), end: CGPoint(x: r.midX, y: r.maxY), options: [])
            let mirrored = CGMutablePath()
            mirrored.addLines(between: nearRidge.map { CGPoint(x: $0.x, y: lakeTop + (lakeTop - $0.y) * 0.6) })
            mirrored.addLine(to: CGPoint(x: r.maxX, y: lakeTop))
            mirrored.addLine(to: CGPoint(x: r.minX, y: lakeTop))
            mirrored.closeSubpath()
            context.setFillColor(p.near.color(0.45))
            context.addPath(mirrored)
            context.fillPath()
            for _ in 0..<70 {
                let y = lakeTop + rng.unit() * water.height
                let spread = r.width * rng.range(0.01, 0.07) * (0.4 + (y - lakeTop) / water.height)
                let x = sun.x + rng.range(-1, 1) * r.width * 0.05
                context.setFillColor(p.light.color(rng.range(0.15, 0.5) * (1 - (y - lakeTop) / water.height * 0.6)))
                context.fill(CGRect(x: x - spread, y: y, width: spread * 2, height: 1.6))
            }
            for _ in 0..<40 {
                let y = lakeTop + rng.unit() * water.height, x = r.minX + rng.unit() * r.width
                context.setFillColor(p.horizon.color(0.12))
                context.fill(CGRect(x: x, y: y, width: r.width * rng.range(0.04, 0.15), height: 1.2))
            }
            context.restoreGState()
        }

        // Grain, for a painted rather than flat look.
        for _ in 0..<9000 {
            let x = r.minX + rng.unit() * r.width, y = r.minY + rng.unit() * r.height
            context.setFillColor((rng.unit() < 0.5 ? RGB(0xFFFFFF) : RGB(0x000000)).color(0.05))
            context.fill(CGRect(x: x, y: y, width: 1.4, height: 1.4))
        }
        context.restoreGState()
    }

    /// Midpoint displacement: a jagged skyline across the width.
    private static func ridgeLine(from x0: CGFloat, to x1: CGFloat, base: CGFloat, amplitude: CGFloat, roughness: Double, rng: inout SplitMix) -> [CGPoint] {
        let count = 129
        var heights = [Double](repeating: 0, count: count)
        heights[0] = rng.range(-0.5, 0.5)
        heights[count - 1] = rng.range(-0.5, 0.5)
        var step = count - 1, scale = 1.0
        while step > 1 {
            let half = step / 2
            for i in stride(from: half, to: count, by: step) {
                heights[i] = (heights[i - half] + heights[i + half]) / 2 + rng.range(-1, 1) * scale
            }
            scale *= roughness
            step = half
        }
        return heights.enumerated().map { i, h in
            CGPoint(x: x0 + (x1 - x0) * CGFloat(i) / CGFloat(count - 1), y: base - amplitude * (0.5 + 0.5 * h))
        }
    }
}
