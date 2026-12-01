import AppKit
import CoreGraphics

/// Pre-rendered high-DPI CGImage sprites for rich visuals at minimal CPU cost.
final class SpriteCache {
    static let shared = SpriteCache()

    struct BulbSprite {
        let glow: CGImage
        let body: CGImage
    }

    private var bulbCache: [LightStyle: [BulbSprite]] = [:]
    private(set) var softSnowflakeSprites: [CGImage] = []
    private(set) var crystalSnowflakeSprites: [CGImage] = []
    private(set) var sparkleSprite: CGImage?
    private(set) var icicleSprites: [CGImage] = []
    private(set) var garlandSwagSprite: CGImage?
    private(set) var cornerTreeSprite: CGImage?
    private(set) var shovelSprite: CGImage?

    private init() {
        softSnowflakeSprites = [7, 11, 16].compactMap { makeSoftSnowflakeSprite(size: $0) }
        crystalSnowflakeSprites = [
            makeCrystalSnowflakeSprite(size: 20, variant: 0),
            makeCrystalSnowflakeSprite(size: 24, variant: 1)
        ].compactMap { $0 }
        sparkleSprite = makeSparkleSprite(size: 22)
        icicleSprites = [
            makeIcicleSprite(width: 10, height: 24),
            makeIcicleSprite(width: 12, height: 36),
            makeIcicleSprite(width: 14, height: 48)
        ].compactMap { $0 }
        garlandSwagSprite = makeGarlandSwagSprite(width: 180, height: 46)
        cornerTreeSprite = makeCornerTreeSprite(width: 120, height: 156)
        shovelSprite = makeShovelSprite(size: 64)
    }

    func bulbSprites(for style: LightStyle) -> [BulbSprite] {
        if let cached = bulbCache[style] {
            return cached
        }
        let sprites = style.colors.compactMap { makeBulbSprite(color: $0) }
        bulbCache[style] = sprites
        return sprites
    }

    // MARK: - Bulbs & Glows

    private func makeBulbSprite(color: NSColor) -> BulbSprite? {
        guard let glow = makeGlowSprite(color: color, size: 84),
              let body = makeBulbBodySprite(color: color, width: 18, height: 25) else {
            return nil
        }
        return BulbSprite(glow: glow, body: body)
    }

    private func makeGlowSprite(color: NSColor, size: Int) -> CGImage? {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: size, height: size, colorSpace: cs) else { return nil }

        let srgb = color.usingColorSpace(.sRGB) ?? color
        let r = srgb.redComponent
        let g = srgb.greenComponent
        let b = srgb.blueComponent

        let colors = [
            CGColor(colorSpace: cs, components: [min(1, r + 0.35), min(1, g + 0.35), min(1, b + 0.35), 0.85])!,
            CGColor(colorSpace: cs, components: [r, g, b, 0.48])!,
            CGColor(colorSpace: cs, components: [r, g, b, 0.16])!,
            CGColor(colorSpace: cs, components: [r, g, b, 0.0])!
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.28, 0.62, 1.0]

        guard let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: locations) else {
            return nil
        }

        let center = CGPoint(x: CGFloat(size) * 0.5, y: CGFloat(size) * 0.5)
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: CGFloat(size) * 0.5,
            options: []
        )
        return ctx.makeImage()
    }

    private func makeBulbBodySprite(color: NSColor, width: Int, height: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: width * scale, height: height * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let srgb = color.usingColorSpace(.sRGB) ?? color
        let r = srgb.redComponent
        let g = srgb.greenComponent
        let b = srgb.blueComponent
        let cx = CGFloat(width) * 0.5
        let h = CGFloat(height)

        let bulbPath = CGMutablePath()
        bulbPath.move(to: CGPoint(x: cx - 3.2, y: h - 2.0))
        bulbPath.addCurve(
            to: CGPoint(x: cx, y: 2.0),
            control1: CGPoint(x: cx - 7.8, y: h * 0.54),
            control2: CGPoint(x: cx - 4.4, y: 2.0)
        )
        bulbPath.addCurve(
            to: CGPoint(x: cx + 3.2, y: h - 2.0),
            control1: CGPoint(x: cx + 4.4, y: 2.0),
            control2: CGPoint(x: cx + 7.8, y: h * 0.54)
        )
        bulbPath.closeSubpath()

        ctx.saveGState()
        ctx.addPath(bulbPath)
        ctx.clip()

        let colors = [
            CGColor(colorSpace: cs, components: [1.0, 1.0, 0.96, 1.0])!,
            CGColor(colorSpace: cs, components: [min(1, r + 0.3), min(1, g + 0.3), min(1, b + 0.3), 0.98])!,
            CGColor(colorSpace: cs, components: [r, g, b, 0.96])!,
            CGColor(colorSpace: cs, components: [r * 0.55, g * 0.55, b * 0.55, 0.96])!
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.22, 0.58, 1.0]

        if let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: locations) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: cx - 1.0, y: h * 0.45),
                startRadius: 0.4,
                endCenter: CGPoint(x: cx, y: h * 0.50),
                endRadius: 10.5,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()

        // Subtle glass rim
        ctx.addPath(bulbPath)
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.25])!)
        ctx.setLineWidth(0.7)
        ctx.strokePath()

        // Crisp specular glint
        ctx.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.85])!)
        ctx.fillEllipse(in: CGRect(x: cx - 3.0, y: h * 0.46, width: 2.4, height: 4.2))

        return ctx.makeImage()
    }

    // MARK: - Snowflakes & Sparkles

    private func makeSoftSnowflakeSprite(size: Int) -> CGImage? {
        let px = size * 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: px, height: px, colorSpace: cs) else { return nil }

        let colors = [
            CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.96])!,
            CGColor(colorSpace: cs, components: [0.94, 0.98, 1.0, 0.55])!,
            CGColor(colorSpace: cs, components: [0.90, 0.96, 1.0, 0.0])!
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.48, 1.0]

        guard let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: locations) else {
            return nil
        }

        let center = CGPoint(x: CGFloat(px) * 0.5, y: CGFloat(px) * 0.5)
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: CGFloat(px) * 0.5,
            options: []
        )
        return ctx.makeImage()
    }

    private func makeCrystalSnowflakeSprite(size: Int, variant: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: size * scale, height: size * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let half = CGFloat(size) * 0.5
        let radius = half - 2.0

        // Soft halo behind crystal
        let haloColors = [
            CGColor(colorSpace: cs, components: [0.92, 0.97, 1.0, 0.38])!,
            CGColor(colorSpace: cs, components: [0.92, 0.97, 1.0, 0.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: haloColors, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: half, y: half),
                startRadius: 0,
                endCenter: CGPoint(x: half, y: half),
                endRadius: half,
                options: []
            )
        }

        ctx.translateBy(x: half, y: half)
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.95])!)
        ctx.setLineCap(.round)

        for i in 0..<6 {
            ctx.saveGState()
            ctx.rotate(by: CGFloat(i) * (.pi / 3.0))

            // Main spoke
            ctx.setLineWidth(variant == 0 ? 1.15 : 1.0)
            ctx.move(to: .zero)
            ctx.addLine(to: CGPoint(x: 0, y: radius))
            ctx.strokePath()

            // Outer chevron branches
            ctx.setLineWidth(0.85)
            let b1 = radius * 0.62
            let len1 = radius * 0.30
            ctx.move(to: CGPoint(x: 0, y: b1))
            ctx.addLine(to: CGPoint(x: -len1 * 0.72, y: b1 + len1 * 0.72))
            ctx.move(to: CGPoint(x: 0, y: b1))
            ctx.addLine(to: CGPoint(x: len1 * 0.72, y: b1 + len1 * 0.72))
            ctx.strokePath()

            if variant == 1 {
                let b2 = radius * 0.34
                let len2 = radius * 0.24
                ctx.move(to: CGPoint(x: 0, y: b2))
                ctx.addLine(to: CGPoint(x: -len2 * 0.75, y: b2 + len2 * 0.68))
                ctx.move(to: CGPoint(x: 0, y: b2))
                ctx.addLine(to: CGPoint(x: len2 * 0.75, y: b2 + len2 * 0.68))
                ctx.strokePath()
            }

            ctx.restoreGState()
        }

        // Tiny bright center dot
        ctx.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)
        ctx.fillEllipse(in: CGRect(x: -1.4, y: -1.4, width: 2.8, height: 2.8))

        return ctx.makeImage()
    }

    private func makeSparkleSprite(size: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: size * scale, height: size * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let c = CGFloat(size) * 0.5
        let r = c - 1.5

        let path = CGMutablePath()
        path.move(to: CGPoint(x: c, y: c - r))
        path.addQuadCurve(to: CGPoint(x: c + r, y: c), control: CGPoint(x: c + 1.2, y: c - 1.2))
        path.addQuadCurve(to: CGPoint(x: c, y: c + r), control: CGPoint(x: c + 1.2, y: c + 1.2))
        path.addQuadCurve(to: CGPoint(x: c - r, y: c), control: CGPoint(x: c - 1.2, y: c + 1.2))
        path.addQuadCurve(to: CGPoint(x: c, y: c - r), control: CGPoint(x: c - 1.2, y: c - 1.2))
        path.closeSubpath()

        ctx.addPath(path)
        ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 0.99, 0.92, 0.95])!)
        ctx.fillPath()

        return ctx.makeImage()
    }

    // MARK: - Pine Garland Swag

    private func makeGarlandSwagSprite(width: Int, height: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: width * scale, height: height * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let w = CGFloat(width)
        let h = CGFloat(height)
        let anchorY = h - 3.0
        let sag: CGFloat = 17.0
        let controlY = anchorY - sag * 2.0
        let midX = w * 0.5

        // Deterministic pseudo-random helper for consistent lush needles
        var seed: UInt64 = 42019
        func nextRand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }

        let needleColors = [
            CGColor(colorSpace: cs, components: [0.06, 0.22, 0.12, 0.92])!,
            CGColor(colorSpace: cs, components: [0.09, 0.30, 0.16, 0.90])!,
            CGColor(colorSpace: cs, components: [0.14, 0.38, 0.20, 0.88])!,
            CGColor(colorSpace: cs, components: [0.18, 0.44, 0.24, 0.80])!
        ]

        ctx.setLineCap(.round)

        // Draw layered spruce needles along the catenary curve
        let steps = 54
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let omt = 1.0 - t
            let px = omt * omt * 0 + 2 * omt * t * midX + t * t * w
            let py = omt * omt * anchorY + 2 * omt * t * controlY + t * t * anchorY

            let dx = 2 * omt * midX + 2 * t * (w - midX)
            let dy = 2 * omt * (controlY - anchorY) + 2 * t * (anchorY - controlY)
            let tangentAngle = atan2(dy, dx)

            for _ in 0..<5 {
                let side: CGFloat = nextRand() > 0.5 ? 1.0 : -1.0
                let spreadAngle = tangentAngle + side * (0.45 + nextRand() * 1.15)
                let len: CGFloat = 5.5 + nextRand() * 8.5
                let colorIdx = Int(nextRand() * CGFloat(needleColors.count)) % needleColors.count

                ctx.setStrokeColor(needleColors[colorIdx])
                ctx.setLineWidth(1.3 + nextRand() * 1.0)
                ctx.move(to: CGPoint(x: px + (nextRand() - 0.5) * 3.0, y: py + (nextRand() - 0.5) * 3.0))
                ctx.addLine(to: CGPoint(
                    x: px + cos(spreadAngle) * len,
                    y: py + sin(spreadAngle) * len
                ))
                ctx.strokePath()
            }
        }

        // Subtle frosty dusting on top needles
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.92, 0.97, 1.0, 0.42])!)
        for i in stride(from: 2, to: steps - 2, by: 4) {
            let t = CGFloat(i) / CGFloat(steps)
            let omt = 1.0 - t
            let px = omt * omt * 0 + 2 * omt * t * midX + t * t * w
            let py = omt * omt * anchorY + 2 * omt * t * controlY + t * t * anchorY
            ctx.fillEllipse(in: CGRect(x: px - 2.0, y: py + 1.5, width: 3.5, height: 2.0))
        }

        // Tiny festive red holly berry clusters & gold accents
        let berryPositions: [CGFloat] = [0.22, 0.50, 0.78]
        for t in berryPositions {
            let omt = 1.0 - t
            let px = omt * omt * 0 + 2 * omt * t * midX + t * t * w
            let py = omt * omt * anchorY + 2 * omt * t * controlY + t * t * anchorY

            let offsets: [(CGFloat, CGFloat)] = [(-2.6, -1.2), (2.2, -1.8), (0.0, 1.8)]
            for (ox, oy) in offsets {
                ctx.setFillColor(CGColor(colorSpace: cs, components: [0.88, 0.14, 0.18, 0.96])!)
                ctx.fillEllipse(in: CGRect(x: px + ox - 2.2, y: py + oy - 2.2, width: 4.4, height: 4.4))
                ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 0.78, 0.78, 0.85])!)
                ctx.fillEllipse(in: CGRect(x: px + ox - 1.0, y: py + oy, width: 1.4, height: 1.4))
            }
        }

        return ctx.makeImage()
    }

    // MARK: - Translucent Icicles

    private func makeIcicleSprite(width: Int, height: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: width * scale, height: height * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let w = CGFloat(width)
        let h = CGFloat(height)
        let cx = w * 0.5

        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1.0, y: h))
        path.addCurve(
            to: CGPoint(x: cx, y: 1.5),
            control1: CGPoint(x: w * 0.18, y: h * 0.55),
            control2: CGPoint(x: cx - 1.2, y: h * 0.18)
        )
        path.addCurve(
            to: CGPoint(x: w - 1.0, y: h),
            control1: CGPoint(x: cx + 1.2, y: h * 0.18),
            control2: CGPoint(x: w * 0.82, y: h * 0.55)
        )
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let colors = [
            CGColor(colorSpace: cs, components: [0.92, 0.97, 1.0, 0.82])!,
            CGColor(colorSpace: cs, components: [0.72, 0.89, 1.0, 0.62])!,
            CGColor(colorSpace: cs, components: [0.96, 0.99, 1.0, 0.48])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: h),
                end: CGPoint(x: 0, y: 0),
                options: []
            )
        }
        ctx.restoreGState()

        // Crisp left specular highlight ridge
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.78])!)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: cx - w * 0.16, y: h - 2.0))
        ctx.addLine(to: CGPoint(x: cx - 0.4, y: h * 0.25))
        ctx.strokePath()

        return ctx.makeImage()
    }

    // MARK: - Cozy Corner Christmas Tree

    private func makeCornerTreeSprite(width: Int, height: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: width * scale, height: height * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        let w = CGFloat(width)
        let cx = w * 0.5

        // Wooden trunk
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.34, 0.21, 0.12, 0.95])!)
        ctx.fill(CGRect(x: cx - 7, y: 4, width: 14, height: 22))

        // 4 layered evergreen tiers (bottom to top)
        struct Tier {
            let baseY: CGFloat
            let topY: CGFloat
            let halfW: CGFloat
            let dark: (CGFloat, CGFloat, CGFloat)
            let light: (CGFloat, CGFloat, CGFloat)
        }

        let tiers: [Tier] = [
            Tier(baseY: 22, topY: 68, halfW: 50, dark: (0.05, 0.22, 0.13), light: (0.11, 0.36, 0.20)),
            Tier(baseY: 48, topY: 94, halfW: 41, dark: (0.06, 0.25, 0.14), light: (0.13, 0.40, 0.22)),
            Tier(baseY: 74, topY: 118, halfW: 31, dark: (0.07, 0.28, 0.16), light: (0.15, 0.44, 0.24)),
            Tier(baseY: 98, topY: 138, halfW: 20, dark: (0.09, 0.32, 0.18), light: (0.18, 0.49, 0.27))
        ]

        for tier in tiers {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: cx, y: tier.topY))
            p.addQuadCurve(
                to: CGPoint(x: cx + tier.halfW, y: tier.baseY + 4),
                control: CGPoint(x: cx + tier.halfW * 0.45, y: (tier.topY + tier.baseY) * 0.48)
            )
            p.addQuadCurve(
                to: CGPoint(x: cx, y: tier.baseY),
                control: CGPoint(x: cx + tier.halfW * 0.45, y: tier.baseY - 4)
            )
            p.addQuadCurve(
                to: CGPoint(x: cx - tier.halfW, y: tier.baseY + 4),
                control: CGPoint(x: cx - tier.halfW * 0.45, y: tier.baseY - 4)
            )
            p.addQuadCurve(
                to: CGPoint(x: cx, y: tier.topY),
                control: CGPoint(x: cx - tier.halfW * 0.45, y: (tier.topY + tier.baseY) * 0.48)
            )
            p.closeSubpath()

            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()

            let gradColors = [
                CGColor(colorSpace: cs, components: [tier.light.0, tier.light.1, tier.light.2, 0.96])!,
                CGColor(colorSpace: cs, components: [tier.dark.0, tier.dark.1, tier.dark.2, 0.98])!
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: cx - tier.halfW * 0.3, y: tier.topY),
                    end: CGPoint(x: cx + tier.halfW * 0.5, y: tier.baseY),
                    options: []
                )
            }
            ctx.restoreGState()

            // Delicate snow-frosted edge on the tips
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.94, 0.98, 1.0, 0.65])!)
            ctx.setLineWidth(1.8)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: cx - tier.halfW + 3, y: tier.baseY + 5))
            ctx.addQuadCurve(
                to: CGPoint(x: cx - tier.halfW * 0.55, y: tier.baseY + 2.5),
                control: CGPoint(x: cx - tier.halfW * 0.78, y: tier.baseY + 1)
            )
            ctx.move(to: CGPoint(x: cx + tier.halfW - 3, y: tier.baseY + 5))
            ctx.addQuadCurve(
                to: CGPoint(x: cx + tier.halfW * 0.55, y: tier.baseY + 2.5),
                control: CGPoint(x: cx + tier.halfW * 0.78, y: tier.baseY + 1)
            )
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Golden star on top
        let starCenter = CGPoint(x: cx, y: 142)
        // Star glow
        let starGlowColors = [
            CGColor(colorSpace: cs, components: [1.0, 0.90, 0.42, 0.85])!,
            CGColor(colorSpace: cs, components: [1.0, 0.78, 0.20, 0.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: starGlowColors, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: starCenter,
                startRadius: 0,
                endCenter: starCenter,
                endRadius: 15,
                options: []
            )
        }

        let starPath = CGMutablePath()
        let outerR: CGFloat = 8.5
        let innerR: CGFloat = 3.8
        for i in 0..<10 {
            let angle = CGFloat(i) * (.pi / 5.0) + (.pi / 2.0)
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: starCenter.x + cos(angle) * r, y: starCenter.y + sin(angle) * r)
            if i == 0 { starPath.move(to: pt) } else { starPath.addLine(to: pt) }
        }
        starPath.closeSubpath()
        ctx.addPath(starPath)
        ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 0.88, 0.34, 1.0])!)
        ctx.fillPath()

        return ctx.makeImage()
    }

    // MARK: - Snow Shovel

    private func makeShovelSprite(size: Int) -> CGImage? {
        let scale = 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = makeContext(width: size * scale, height: size * scale, colorSpace: cs) else {
            return nil
        }
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        // Subtle drop shadow for visibility on both light & dark wallpapers
        ctx.setShadow(
            offset: CGSize(width: 1.5, height: -2.0),
            blur: 3.0,
            color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.38])!
        )

        // Draw diagonally: handle at top-right, scoop blade at bottom-left
        ctx.saveGState()
        ctx.translateBy(x: 32, y: 32)
        ctx.rotate(by: -0.68) // ~ -39 deg tilt

        // Wooden shaft
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.64, 0.42, 0.22, 1.0])!)
        ctx.setLineWidth(4.4)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 0, y: -4))
        ctx.addLine(to: CGPoint(x: 0, y: 24))
        ctx.strokePath()

        // Shaft highlight
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.80, 0.58, 0.34, 0.85])!)
        ctx.setLineWidth(1.4)
        ctx.move(to: CGPoint(x: -1.0, y: -2))
        ctx.addLine(to: CGPoint(x: -1.0, y: 22))
        ctx.strokePath()

        // Red D-grip handle at top
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.86, 0.16, 0.18, 1.0])!)
        ctx.setLineWidth(3.2)
        let gripRect = CGRect(x: -6.5, y: 22, width: 13, height: 8)
        let gripPath = CGPath(roundedRect: gripRect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        ctx.addPath(gripPath)
        ctx.strokePath()

        // Festive red scoop blade
        let bladePath = CGMutablePath()
        bladePath.move(to: CGPoint(x: -12, y: -2))
        bladePath.addLine(to: CGPoint(x: 12, y: -2))
        bladePath.addQuadCurve(to: CGPoint(x: 14, y: -22), control: CGPoint(x: 15, y: -12))
        bladePath.addLine(to: CGPoint(x: -14, y: -22))
        bladePath.addQuadCurve(to: CGPoint(x: -12, y: -2), control: CGPoint(x: -15, y: -12))
        bladePath.closeSubpath()

        ctx.saveGState()
        ctx.addPath(bladePath)
        ctx.clip()

        let bladeColors = [
            CGColor(colorSpace: cs, components: [0.96, 0.22, 0.22, 1.0])!,
            CGColor(colorSpace: cs, components: [0.74, 0.10, 0.14, 1.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: bladeColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: -12, y: -2),
                end: CGPoint(x: 12, y: -22),
                options: []
            )
        }
        ctx.restoreGState()

        // Blade center rib
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 0.48, 0.48, 0.55])!)
        ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: 0, y: -3))
        ctx.addLine(to: CGPoint(x: 0, y: -18))
        ctx.strokePath()

        // Metallic silver scraping edge at bottom of blade
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.86, 0.90, 0.94, 1.0])!)
        ctx.fill(CGRect(x: -14, y: -24.5, width: 28, height: 3.2))

        ctx.restoreGState()
        return ctx.makeImage()
    }

    private func makeContext(width: Int, height: Int, colorSpace: CGColorSpace) -> CGContext? {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}
