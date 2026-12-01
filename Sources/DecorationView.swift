import AppKit
import QuartzCore

/// Ultra-efficient GPU-composited Christmas overlay view.
/// Supports deeper bottom snowdrifts, snow accumulation on open windows, and interactive snow-shoveling.
final class DecorationView: NSView {
    private struct BulbNode {
        let glowLayer: CALayer
        let bodyLayer: CALayer
        let sparkleLayer: CALayer
        let phase: Double
        let speed: Double
        let index: Int
        let normalizedX: Double
    }

    private struct TreeOrnamentNode {
        let glowLayer: CALayer
        let phase: Double
        let speed: Double
    }

    private struct FlakeNode {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var speedY: CGFloat
        var driftAmp: CGFloat
        var driftFreq: CGFloat
        var phase: CGFloat
        var size: CGFloat
        var isCrystal: Bool
        var angle: CGFloat
        var rotSpeed: CGFloat
    }

    private struct WindowSnowState {
        let windowID: Int
        let container: CALayer
        let backLayer: CAShapeLayer
        let fillLayer: CAShapeLayer
        let rimLayer: CAShapeLayer
        var minX: CGFloat
        var maxX: CGFloat
        var topY: CGFloat
        var visibleRanges: [(CGFloat, CGFloat)]
        var heights: [CGFloat]
        var hasSnow: Bool
        var pathDirty: Bool
    }

    private struct TossedParticle {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var life: CGFloat
        var maxLife: CGFloat
        var active: Bool
    }

    var onExitShovelMode: (() -> Void)?

    private let rootLayer = CALayer()

    // Bottom snowbank layers
    private let snowBankContainer = CALayer()
    private let snowBackLayer = CAShapeLayer()
    private let snowFillLayer = CAShapeLayer()
    private let snowRimLayer = CAShapeLayer()

    // Open-window snowbank container (each window owns its own GPU-positioned sublayer)
    private let windowSnowContainer = CALayer()

    // Corner Christmas tree
    private let cornerTreeContainer = CALayer()
    private let cornerTreeImageLayer = CALayer()
    private var treeOrnaments: [TreeOrnamentNode] = []

    // Falling snow & tossed shovel particles
    private let flakesContainer = CALayer()
    private let tossedContainer = CALayer()

    // Top decorations
    private let iciclesContainer = CALayer()
    private let garlandContainer = CALayer()
    private let lightsContainer = CALayer()
    private let wireLayer = CAShapeLayer()

    // Shovel UI layers
    private let shovelLayer = CALayer()
    private let shovelBannerLayer = CALayer()
    private let shovelBannerText = CATextLayer()

    private var bulbNodes: [BulbNode] = []
    private var flakeNodes: [FlakeNode] = []
    private var tossedParticles: [TossedParticle] = []
    private var nextParticleIndex = 0

    // Bottom snow heightfield
    private var topInset: CGFloat = 24
    private var isPrimaryScreen: Bool = true
    private let bucketWidth: CGFloat = 6.0
    private var snowHeights: [CGFloat] = []
    private let maxSnowHeight: CGFloat = 110.0
    private var hasAccumulatedSnow = false
    private var snowDirty = false

    // Window snow heightfields keyed by windowID
    private let windowBucketWidth: CGFloat = 6.0
    private let maxWindowSnowHeight: CGFloat = 28.0
    private var windowSnowStates: [Int: WindowSnowState] = [:]
    private var windowSnowOrder: [Int] = []
    private var windowSnowDirty = false

    // Shovel interaction state
    private(set) var isShovelMode = false
    private var lastShovelPos: CGPoint?
    private var shovelTilt: CGFloat = 0.0

    private var elapsedTime: Double = 0.0
    private var windPhase: Double = 0.0
    private var flurryRemaining: Double = 0.0
    private var lastStyle: LightStyle = AppSettings.shared.lightStyle
    private var lastDensity: SnowDensity = AppSettings.shared.snowDensity

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.layer = rootLayer
        self.wantsLayer = true

        rootLayer.isOpaque = false
        rootLayer.backgroundColor = nil

        setupLayerHierarchy()
        rebuildGeometry(topInset: 24)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    private func setupLayerHierarchy() {
        // 1. Corner Christmas tree
        if let treeImg = SpriteCache.shared.cornerTreeSprite {
            cornerTreeImageLayer.contents = treeImg
            cornerTreeImageLayer.bounds = CGRect(x: 0, y: 0, width: 120, height: 156)
            cornerTreeImageLayer.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            cornerTreeContainer.addSublayer(cornerTreeImageLayer)
        }
        rootLayer.addSublayer(cornerTreeContainer)

        // 2. Open-window snowbanks (per-window GPU-positioned sublayers)
        rootLayer.addSublayer(windowSnowContainer)

        // 3. Bottom snowbank
        snowBackLayer.fillColor = CGColor(red: 0.80, green: 0.89, blue: 0.98, alpha: 0.56)
        snowBankContainer.addSublayer(snowBackLayer)

        snowFillLayer.fillColor = CGColor(red: 0.95, green: 0.98, blue: 1.0, alpha: 0.92)
        snowBankContainer.addSublayer(snowFillLayer)

        snowRimLayer.fillColor = nil
        snowRimLayer.strokeColor = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.88)
        snowRimLayer.lineWidth = 1.6
        snowRimLayer.lineJoin = .round
        snowBankContainer.addSublayer(snowRimLayer)

        rootLayer.addSublayer(snowBankContainer)

        // 4. Falling snowflakes & tossed shovel puffs
        rootLayer.addSublayer(flakesContainer)
        rootLayer.addSublayer(tossedContainer)
        initTossedParticlePool()

        // 5. Top holiday decorations
        rootLayer.addSublayer(iciclesContainer)
        rootLayer.addSublayer(garlandContainer)

        wireLayer.fillColor = nil
        wireLayer.strokeColor = CGColor(red: 0.08, green: 0.16, blue: 0.10, alpha: 0.90)
        wireLayer.lineWidth = 2.0
        wireLayer.lineCap = .round
        lightsContainer.addSublayer(wireLayer)
        rootLayer.addSublayer(lightsContainer)

        // 6. Snow shovel sprite & hint banner
        if let sImg = SpriteCache.shared.shovelSprite {
            shovelLayer.contents = sImg
            shovelLayer.bounds = CGRect(x: 0, y: 0, width: 64, height: 64)
            shovelLayer.anchorPoint = CGPoint(x: 0.30, y: 0.25) // Blade edge right at cursor!
            shovelLayer.isHidden = true
            rootLayer.addSublayer(shovelLayer)
        }

        setupShovelBanner()
    }

    private func setupShovelBanner() {
        shovelBannerLayer.backgroundColor = CGColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 0.82)
        shovelBannerLayer.borderColor = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22)
        shovelBannerLayer.borderWidth = 1.0
        shovelBannerLayer.cornerRadius = 15.0
        shovelBannerLayer.bounds = CGRect(x: 0, y: 0, width: 450, height: 30)
        shovelBannerLayer.isHidden = true

        shovelBannerText.string = "Snow Shovel Active — sweep over snow  •  Esc or right-click to exit"
        shovelBannerText.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        shovelBannerText.fontSize = 12.5
        shovelBannerText.foregroundColor = CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 0.96)
        shovelBannerText.alignmentMode = .center
        shovelBannerText.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        shovelBannerText.frame = CGRect(x: 10, y: 5, width: 430, height: 19)
        shovelBannerLayer.addSublayer(shovelBannerText)

        rootLayer.addSublayer(shovelBannerLayer)
    }

    private func initTossedParticlePool() {
        let softs = SpriteCache.shared.softSnowflakeSprites
        let sprite = softs.last ?? softs.first
        tossedParticles.removeAll()

        for _ in 0..<48 {
            let layer = CALayer()
            layer.contents = sprite
            layer.bounds = CGRect(x: 0, y: 0, width: 9, height: 9)
            layer.isHidden = true
            tossedContainer.addSublayer(layer)
            tossedParticles.append(TossedParticle(
                layer: layer,
                x: 0, y: 0, vx: 0, vy: 0,
                life: 0, maxLife: 0.6, active: false
            ))
        }
    }

    func configure(topInset: CGFloat, isPrimaryScreen: Bool) {
        self.topInset = topInset
        self.isPrimaryScreen = isPrimaryScreen
        rebuildGeometry(topInset: topInset)
        syncSettings()
    }

    func triggerFlurry() {
        flurryRemaining = 4.5
    }

    func setShovelMode(_ active: Bool) {
        isShovelMode = active
        lastShovelPos = nil
        shovelTilt = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shovelLayer.isHidden = !active
        shovelBannerLayer.isHidden = !(active && isPrimaryScreen)
        if active && isPrimaryScreen {
            shovelBannerLayer.position = CGPoint(x: bounds.width * 0.5, y: bounds.height - topInset - 58.0)
        }
        CATransaction.commit()
    }

    func syncSettings() {
        let settings = AppSettings.shared

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        rootLayer.opacity = settings.opacityLevel.alpha

        lightsContainer.isHidden = !settings.isEnabled || !settings.showLights
        garlandContainer.isHidden = !settings.isEnabled || !settings.showGarland
        iciclesContainer.isHidden = !settings.isEnabled || !settings.showIcicles
        cornerTreeContainer.isHidden = !settings.isEnabled || !settings.showCornerTree || !isPrimaryScreen
        flakesContainer.isHidden = !settings.isEnabled || !settings.showSnow
        snowBankContainer.isHidden = !settings.isEnabled || !settings.accumulateSnow || !hasAccumulatedSnow
        windowSnowContainer.isHidden = !settings.isEnabled || !settings.accumulateOnWindows

        if lastStyle != settings.lightStyle {
            lastStyle = settings.lightStyle
            rebuildLightsAndGarland()
            rebuildCornerTreeOrnaments()
        }
        if lastDensity != settings.snowDensity {
            lastDensity = settings.snowDensity
            rebuildSnowflakes()
        }
        if !settings.accumulateSnow && hasAccumulatedSnow {
            clearBottomSnowInternal()
        }
        if !settings.accumulateOnWindows && !windowSnowStates.isEmpty {
            clearWindowSnowInternal()
        }

        if settings.showLights {
            updateLights(mode: settings.blinkMode)
        }

        CATransaction.commit()
    }

    func clearSnow() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clearBottomSnowInternal()
        clearWindowSnowInternal()
        CATransaction.commit()
    }

    private func clearBottomSnowInternal() {
        for i in 0..<snowHeights.count {
            snowHeights[i] = 0
        }
        hasAccumulatedSnow = false
        snowDirty = false
        snowBackLayer.path = nil
        snowFillLayer.path = nil
        snowRimLayer.path = nil
        snowBankContainer.isHidden = true
    }

    private func clearWindowSnowInternal() {
        for key in windowSnowStates.keys {
            if var state = windowSnowStates[key] {
                for i in 0..<state.heights.count {
                    state.heights[i] = 0
                }
                state.hasSnow = false
                state.pathDirty = false
                state.backLayer.path = nil
                state.fillLayer.path = nil
                state.rimLayer.path = nil
                windowSnowStates[key] = state
            }
        }
        windowSnowDirty = false
    }

    // MARK: - Open Window Ledges Update

    /// Updates open window positions and returns true if any window moved or changed.
    @discardableResult
    func updateWindowLedges(_ globalLedges: [WindowLedge]) -> Bool {
        guard let win = self.window else { return false }
        let origin = win.frame.origin
        let viewW = bounds.width
        let viewH = bounds.height
        let maxAllowedTopY = viewH - topInset - 18.0

        var activeIDs = Set<Int>()
        var newOrder: [Int] = []
        var anyMoved = false

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for ledge in globalLedges {
            let localTopY = ledge.topY - origin.y
            guard localTopY > 24.0 && localTopY < maxAllowedTopY else { continue }

            let localMinX = ledge.minX - origin.x
            let localMaxX = ledge.maxX - origin.x
            guard localMaxX > 0 && localMinX < viewW else { continue }

            let clampedRanges: [(CGFloat, CGFloat)] = ledge.visibleRanges.compactMap { (a, b) in
                let la = max(0, a - origin.x)
                let lb = min(viewW, b - origin.x)
                return (lb - la >= 24.0) ? (la, lb) : nil
            }
            guard !clampedRanges.isEmpty else { continue }

            activeIDs.insert(ledge.windowID)
            newOrder.append(ledge.windowID)

            let span = max(windowBucketWidth, localMaxX - localMinX)
            let bucketCount = max(2, Int(ceil(span / windowBucketWidth)) + 1)

            if var existing = windowSnowStates[ledge.windowID] {
                let dx = abs(existing.minX - localMinX)
                let dy = abs(existing.topY - localTopY)
                let moved = dx > 0.25 || dy > 0.25
                let resized = existing.heights.count != bucketCount
                let rangesChanged = !rangesEqual(existing.visibleRanges, clampedRanges, oldOriginX: existing.minX, newOriginX: localMinX)

                if moved {
                    anyMoved = true
                    // Instant GPU translation — zero Bezier path rebuild needed!
                    existing.container.position = CGPoint(x: localMinX, y: localTopY - 1.0)
                }
                if resized {
                    anyMoved = true
                    var resampled = Array(repeating: CGFloat(0), count: bucketCount)
                    let oldCount = existing.heights.count
                    if oldCount > 1 {
                        for i in 0..<bucketCount {
                            let src = min(oldCount - 1, Int(CGFloat(i) / CGFloat(bucketCount - 1) * CGFloat(oldCount - 1)))
                            resampled[i] = existing.heights[src]
                        }
                    }
                    existing.heights = resampled
                    existing.pathDirty = true
                    windowSnowDirty = true
                }
                if rangesChanged {
                    existing.pathDirty = true
                    windowSnowDirty = true
                }

                existing.minX = localMinX
                existing.maxX = localMaxX
                existing.topY = localTopY
                existing.visibleRanges = clampedRanges
                windowSnowStates[ledge.windowID] = existing
            } else {
                let container = CALayer()
                container.position = CGPoint(x: localMinX, y: localTopY - 1.0)

                let backLayer = CAShapeLayer()
                backLayer.fillColor = CGColor(red: 0.80, green: 0.89, blue: 0.98, alpha: 0.50)
                container.addSublayer(backLayer)

                let fillLayer = CAShapeLayer()
                fillLayer.fillColor = CGColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 0.92)
                container.addSublayer(fillLayer)

                let rimLayer = CAShapeLayer()
                rimLayer.fillColor = nil
                rimLayer.strokeColor = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.90)
                rimLayer.lineWidth = 1.4
                rimLayer.lineJoin = .round
                container.addSublayer(rimLayer)

                windowSnowContainer.addSublayer(container)

                windowSnowStates[ledge.windowID] = WindowSnowState(
                    windowID: ledge.windowID,
                    container: container,
                    backLayer: backLayer,
                    fillLayer: fillLayer,
                    rimLayer: rimLayer,
                    minX: localMinX,
                    maxX: localMaxX,
                    topY: localTopY,
                    visibleRanges: clampedRanges,
                    heights: Array(repeating: 0, count: bucketCount),
                    hasSnow: false,
                    pathDirty: false
                )
            }
        }

        // Remove closed/hidden windows
        let staleIDs = windowSnowStates.keys.filter { !activeIDs.contains($0) }
        for id in staleIDs {
            windowSnowStates[id]?.container.removeFromSuperlayer()
            windowSnowStates.removeValue(forKey: id)
        }

        CATransaction.commit()

        windowSnowOrder = newOrder
        return anyMoved
    }

    private func rangesEqual(
        _ a: [(CGFloat, CGFloat)],
        _ b: [(CGFloat, CGFloat)],
        oldOriginX: CGFloat,
        newOriginX: CGFloat
    ) -> Bool {
        guard a.count == b.count else { return false }
        for i in 0..<a.count {
            let relA0 = a[i].0 - oldOriginX
            let relA1 = a[i].1 - oldOriginX
            let relB0 = b[i].0 - newOriginX
            let relB1 = b[i].1 - newOriginX
            if abs(relA0 - relB0) > 1.5 || abs(relA1 - relB1) > 1.5 {
                return false
            }
        }
        return true
    }

    // MARK: - Mouse / Keyboard Events (Active Only in Shovel Mode)

    override func mouseMoved(with event: NSEvent) {
        guard isShovelMode else { return }
        let pt = convert(event.locationInWindow, from: nil)
        handleShovelMove(to: pt, strong: false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isShovelMode else { return }
        let pt = convert(event.locationInWindow, from: nil)
        handleShovelMove(to: pt, strong: true)
    }

    override func mouseDown(with event: NSEvent) {
        guard isShovelMode else { return }
        let pt = convert(event.locationInWindow, from: nil)
        handleShovelMove(to: pt, strong: true)
    }

    override func rightMouseDown(with event: NSEvent) {
        if isShovelMode {
            onExitShovelMode?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if isShovelMode && event.keyCode == 53 { // Escape
            onExitShovelMode?()
        }
    }

    private func handleShovelMove(to pt: CGPoint, strong: Bool) {
        let prev = lastShovelPos ?? pt
        let dx = pt.x - prev.x
        let dy = pt.y - prev.y
        lastShovelPos = pt

        // Subtle dynamic shovel tilt following swipe direction
        let targetTilt = max(-0.45, min(0.45, -dx * 0.025))
        shovelTilt = shovelTilt * 0.72 + targetTilt * 0.28

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shovelLayer.position = pt
        shovelLayer.setAffineTransform(CGAffineTransform(rotationAngle: shovelTilt))
        CATransaction.commit()

        let radius: CGFloat = strong ? 38.0 : 30.0
        let power: CGFloat = strong ? 1.0 : 0.72
        let swipeVX = max(-180, min(180, dx * 12.0))
        let swipeVY = max(45, min(200, abs(dx) * 5.0 + max(0, dy * 8.0) + 65.0))

        // 1. Scoop from bottom snowbank
        if AppSettings.shared.accumulateSnow && hasAccumulatedSnow && pt.y <= maxSnowHeight + radius {
            let scooped = scoopFromBottomSnow(at: pt, radius: radius, power: power)
            if scooped > 0.4 {
                spawnTossedSnow(at: pt, count: min(7, Int(scooped * 0.4) + 2), vx: swipeVX, vy: swipeVY)
            }
        }

        // 2. Scoop from open-window snowbanks
        if AppSettings.shared.accumulateOnWindows {
            let scoopedWin = scoopFromWindowSnow(at: pt, radius: radius, power: power)
            if scoopedWin > 0.4 {
                spawnTossedSnow(at: pt, count: min(6, Int(scoopedWin * 0.45) + 2), vx: swipeVX, vy: swipeVY)
            }
        }
    }

    private func scoopFromBottomSnow(at pt: CGPoint, radius: CGFloat, power: CGFloat) -> CGFloat {
        let count = snowHeights.count
        guard count > 2 else { return 0 }

        let centerBucket = Int(pt.x / bucketWidth)
        let bucketRadius = Int(ceil(radius / bucketWidth))
        let minB = max(0, centerBucket - bucketRadius)
        let maxB = min(count - 1, centerBucket + bucketRadius)
        guard minB <= maxB else { return 0 }

        var totalRemoved: CGFloat = 0

        for b in minB...maxB {
            let bx = CGFloat(b) * bucketWidth
            let distX = abs(bx - pt.x)
            if distX > radius { continue }
            let h = snowHeights[b]
            if h <= 0.2 { continue }

            // Check vertical overlap with the shovel blade
            let bladeBottom = max(0, pt.y - radius * 0.45)
            if bladeBottom < h {
                let falloff = cos((distX / radius) * (.pi * 0.5))
                let remove = min(h, max(h - bladeBottom, 6.0) * falloff * power)
                if remove > 0.1 {
                    snowHeights[b] = max(0, h - remove)
                    totalRemoved += remove
                }
            }
        }

        if totalRemoved > 0.1 {
            snowDirty = true
        }
        return totalRemoved
    }

    private func scoopFromWindowSnow(at pt: CGPoint, radius: CGFloat, power: CGFloat) -> CGFloat {
        var totalRemoved: CGFloat = 0

        for id in windowSnowOrder {
            guard var state = windowSnowStates[id], state.hasSnow else { continue }
            guard pt.y >= state.topY - 14.0 && pt.y <= state.topY + maxWindowSnowHeight + radius * 0.6 else {
                continue
            }
            guard pt.x >= state.minX - radius && pt.x <= state.maxX + radius else { continue }

            let count = state.heights.count
            let centerB = Int((pt.x - state.minX) / windowBucketWidth)
            let rB = Int(ceil(radius / windowBucketWidth))
            let minB = max(0, centerB - rB)
            let maxB = min(count - 1, centerB + rB)
            guard minB <= maxB else { continue }

            var removedHere: CGFloat = 0
            for b in minB...maxB {
                let bx = state.minX + CGFloat(b) * windowBucketWidth
                let distX = abs(bx - pt.x)
                if distX > radius { continue }
                let h = state.heights[b]
                if h <= 0.2 { continue }

                let falloff = cos((distX / radius) * (.pi * 0.5))
                let remove = min(h, max(h * 0.75, 5.0) * falloff * power)
                if remove > 0.1 {
                    state.heights[b] = max(0, h - remove)
                    removedHere += remove
                }
            }

            if removedHere > 0.1 {
                state.hasSnow = state.heights.contains { $0 > 0.4 }
                state.pathDirty = true
                windowSnowStates[id] = state
                totalRemoved += removedHere
                windowSnowDirty = true
            }
        }

        return totalRemoved
    }

    private func spawnTossedSnow(at pt: CGPoint, count: Int, vx: CGFloat, vy: CGFloat) {
        guard !tossedParticles.isEmpty else { return }

        for _ in 0..<count {
            let idx = nextParticleIndex
            nextParticleIndex = (nextParticleIndex + 1) % tossedParticles.count

            let size = CGFloat.random(in: 5.0...11.0)
            tossedParticles[idx].x = pt.x + CGFloat.random(in: -14...14)
            tossedParticles[idx].y = pt.y + CGFloat.random(in: -4...10)
            tossedParticles[idx].vx = vx + CGFloat.random(in: -55...55)
            tossedParticles[idx].vy = vy + CGFloat.random(in: 20...90)
            tossedParticles[idx].life = 0
            tossedParticles[idx].maxLife = CGFloat.random(in: 0.45...0.90)
            tossedParticles[idx].active = true

            let layer = tossedParticles[idx].layer
            layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            layer.position = CGPoint(x: tossedParticles[idx].x, y: tossedParticles[idx].y)
            layer.opacity = 0.92
            layer.isHidden = false
        }
    }

    // MARK: - Geometry Setup

    private func rebuildGeometry(topInset: CGFloat) {
        self.topInset = topInset

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let bucketCount = max(2, Int(ceil(bounds.width / bucketWidth)) + 1)
        if snowHeights.count != bucketCount {
            snowHeights = Array(repeating: 0, count: bucketCount)
            hasAccumulatedSnow = false
            snowBackLayer.path = nil
            snowFillLayer.path = nil
            snowRimLayer.path = nil
        }

        rebuildIcicles()
        rebuildLightsAndGarland()
        rebuildCornerTree()
        rebuildSnowflakes()

        if isShovelMode && isPrimaryScreen {
            shovelBannerLayer.position = CGPoint(x: bounds.width * 0.5, y: bounds.height - topInset - 58.0)
        }

        CATransaction.commit()
    }

    private func rebuildIcicles() {
        iciclesContainer.sublayers?.forEach { $0.removeFromSuperlayer() }

        let width = bounds.width
        let height = bounds.height
        let sprites = SpriteCache.shared.icicleSprites
        guard width > 0, height > 0, !sprites.isEmpty else { return }

        let anchorY = height - topInset
        var x: CGFloat = 18.0
        var idx = 0

        while x < width - 16.0 {
            let spriteIdx = (idx * 7 + 3) % sprites.count
            let sprite = sprites[spriteIdx]
            let w: CGFloat = CGFloat(sprite.width) * 0.5
            let h: CGFloat = CGFloat(sprite.height) * 0.5

            let layer = CALayer()
            layer.contents = sprite
            layer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            layer.anchorPoint = CGPoint(x: 0.5, y: 1.0)
            layer.position = CGPoint(x: x, y: anchorY + 1.0)
            layer.opacity = Float(0.68 + Double((idx * 13) % 30) * 0.01)
            iciclesContainer.addSublayer(layer)

            x += 24.0 + CGFloat((idx * 19) % 34)
            idx += 1
        }
    }

    private func rebuildLightsAndGarland() {
        lightsContainer.sublayers?.forEach { sub in
            if sub !== wireLayer { sub.removeFromSuperlayer() }
        }
        garlandContainer.sublayers?.forEach { $0.removeFromSuperlayer() }
        bulbNodes.removeAll()

        let width = bounds.width
        let height = bounds.height
        guard width > 0, height > 0 else { return }

        let anchorY = height - topInset
        let swagSpan: CGFloat = 176.0
        let numSwags = max(2, Int(round(width / swagSpan)))
        let actualSpan = width / CGFloat(numSwags)
        let sag: CGFloat = 17.0

        let path = CGMutablePath()
        let sprites = SpriteCache.shared.bulbSprites(for: AppSettings.shared.lightStyle)
        let sparkleImg = SpriteCache.shared.sparkleSprite
        let garlandImg = SpriteCache.shared.garlandSwagSprite
        guard !sprites.isEmpty else { return }

        let bulbsPerSwag = 4
        var globalIndex = 0
        let socketColor = CGColor(red: 0.12, green: 0.18, blue: 0.13, alpha: 0.96)
        let collarColor = CGColor(red: 0.72, green: 0.58, blue: 0.28, alpha: 0.90)

        for s in 0..<numSwags {
            let x0 = CGFloat(s) * actualSpan
            let x1 = CGFloat(s + 1) * actualSpan
            let midX = (x0 + x1) * 0.5
            let controlY = anchorY - sag * 2.0

            if let gImg = garlandImg {
                let gLayer = CALayer()
                gLayer.contents = gImg
                gLayer.bounds = CGRect(x: 0, y: 0, width: actualSpan + 4.0, height: 46.0)
                gLayer.anchorPoint = CGPoint(x: 0.5, y: 1.0)
                gLayer.position = CGPoint(x: midX, y: anchorY + 3.0)
                garlandContainer.addSublayer(gLayer)
            }

            if s == 0 {
                path.move(to: CGPoint(x: x0, y: anchorY))
            }
            path.addQuadCurve(
                to: CGPoint(x: x1, y: anchorY),
                control: CGPoint(x: midX, y: controlY)
            )

            for b in 0..<bulbsPerSwag {
                let t = (CGFloat(b) + 0.5) / CGFloat(bulbsPerSwag)
                let omt = 1.0 - t

                let bx = omt * omt * x0 + 2 * omt * t * midX + t * t * x1
                let by = omt * omt * anchorY + 2 * omt * t * controlY + t * t * anchorY

                let dx = 2 * omt * (midX - x0) + 2 * t * (x1 - midX)
                let dy = 2 * omt * (controlY - anchorY) + 2 * t * (anchorY - controlY)
                let angle = atan2(dy, dx) * 0.45

                let sprite = sprites[globalIndex % sprites.count]

                let holder = CALayer()
                holder.position = CGPoint(x: bx, y: by)
                holder.transform = CATransform3DMakeRotation(angle, 0, 0, 1)

                let glowLayer = CALayer()
                glowLayer.contents = sprite.glow
                glowLayer.bounds = CGRect(x: 0, y: 0, width: 52, height: 52)
                glowLayer.position = CGPoint(x: 0, y: -12.0)
                glowLayer.opacity = 0.78
                holder.addSublayer(glowLayer)

                let socketLayer = CALayer()
                socketLayer.backgroundColor = socketColor
                socketLayer.cornerRadius = 1.0
                socketLayer.bounds = CGRect(x: 0, y: 0, width: 5.0, height: 4.5)
                socketLayer.position = CGPoint(x: 0, y: -1.8)
                holder.addSublayer(socketLayer)

                let collarLayer = CALayer()
                collarLayer.backgroundColor = collarColor
                collarLayer.bounds = CGRect(x: 0, y: 0, width: 5.4, height: 1.4)
                collarLayer.position = CGPoint(x: 0, y: -4.2)
                holder.addSublayer(collarLayer)

                let bodyLayer = CALayer()
                bodyLayer.contents = sprite.body
                bodyLayer.bounds = CGRect(x: 0, y: 0, width: 11.2, height: 15.6)
                bodyLayer.position = CGPoint(x: 0, y: -11.2)
                bodyLayer.opacity = 0.96
                holder.addSublayer(bodyLayer)

                let sparkleLayer = CALayer()
                sparkleLayer.contents = sparkleImg
                sparkleLayer.bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
                sparkleLayer.position = CGPoint(x: 0, y: -11.5)
                sparkleLayer.opacity = 0.0
                holder.addSublayer(sparkleLayer)

                lightsContainer.addSublayer(holder)

                bulbNodes.append(BulbNode(
                    glowLayer: glowLayer,
                    bodyLayer: bodyLayer,
                    sparkleLayer: sparkleLayer,
                    phase: Double(globalIndex) * 0.85 + Double.random(in: 0...0.6),
                    speed: Double.random(in: 1.4...2.5),
                    index: globalIndex,
                    normalizedX: Double(bx / max(1, width))
                ))
                globalIndex += 1
            }
        }

        wireLayer.path = path
    }

    private func rebuildCornerTree() {
        let width = bounds.width
        guard width > 0 else { return }
        cornerTreeImageLayer.position = CGPoint(x: width - 78.0, y: 4.0)
        rebuildCornerTreeOrnaments()
    }

    private func rebuildCornerTreeOrnaments() {
        for node in treeOrnaments {
            node.glowLayer.removeFromSuperlayer()
        }
        treeOrnaments.removeAll()

        let sprites = SpriteCache.shared.bulbSprites(for: AppSettings.shared.lightStyle)
        guard !sprites.isEmpty else { return }

        let basePos = cornerTreeImageLayer.position
        let points: [(CGFloat, CGFloat)] = [
            (-24, 34), (4, 38), (26, 32),
            (-18, 60), (12, 62), (-4, 78),
            (-12, 92), (10, 90), (0, 114)
        ]

        for (i, pt) in points.enumerated() {
            let sprite = sprites[i % sprites.count]
            let ornament = CALayer()
            ornament.contents = sprite.glow
            ornament.bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
            ornament.position = CGPoint(x: basePos.x + pt.0, y: basePos.y + pt.1)
            ornament.opacity = 0.85

            let dot = CALayer()
            dot.backgroundColor = CGColor(red: 1, green: 0.98, blue: 0.92, alpha: 0.9)
            dot.cornerRadius = 2.0
            dot.bounds = CGRect(x: 0, y: 0, width: 4.0, height: 4.0)
            dot.position = CGPoint(x: 9, y: 9)
            ornament.addSublayer(dot)

            cornerTreeContainer.addSublayer(ornament)
            treeOrnaments.append(TreeOrnamentNode(
                glowLayer: ornament,
                phase: Double(i) * 1.15,
                speed: Double.random(in: 1.5...2.8)
            ))
        }
    }

    private func rebuildSnowflakes() {
        let targetCount = AppSettings.shared.snowDensity.flakeCount

        while flakeNodes.count > targetCount {
            if let last = flakeNodes.popLast() {
                last.layer.removeFromSuperlayer()
            }
        }

        while flakeNodes.count < targetCount {
            let node = makeFlakeNode(randomY: true)
            flakesContainer.addSublayer(node.layer)
            flakeNodes.append(node)
        }
    }

    private func makeFlakeNode(randomY: Bool) -> FlakeNode {
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        let depth = CGFloat.random(in: 0.0...1.0)
        let isCrystal = depth > 0.68 && !SpriteCache.shared.crystalSnowflakeSprites.isEmpty

        let size: CGFloat = isCrystal ? (11.0 + depth * 7.5) : (4.5 + depth * 6.5)
        let speedY = 24.0 + depth * 44.0

        let x = CGFloat.random(in: 0...width)
        let y = randomY ? CGFloat.random(in: 0...height) : height + CGFloat.random(in: 6...44)

        let layer = CALayer()
        if isCrystal {
            let crystals = SpriteCache.shared.crystalSnowflakeSprites
            layer.contents = crystals[Int.random(in: 0..<crystals.count)]
        } else {
            let softs = SpriteCache.shared.softSnowflakeSprites
            if !softs.isEmpty {
                let idx = min(softs.count - 1, Int(depth * CGFloat(softs.count)))
                layer.contents = softs[idx]
            }
        }

        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.position = CGPoint(x: x, y: y)
        layer.opacity = Float(isCrystal ? (0.62 + depth * 0.32) : (0.38 + depth * 0.50))

        return FlakeNode(
            layer: layer,
            x: x,
            y: y,
            vx: 0,
            speedY: speedY,
            driftAmp: CGFloat.random(in: 8.0...22.0) * (0.6 + depth * 0.6),
            driftFreq: CGFloat.random(in: 0.6...1.5),
            phase: CGFloat.random(in: 0...(2 * .pi)),
            size: size,
            isCrystal: isCrystal,
            angle: CGFloat.random(in: 0...(2 * .pi)),
            rotSpeed: CGFloat.random(in: -0.9...0.9)
        )
    }

    private func respawnFlake(at index: Int) {
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        flakeNodes[index].x = CGFloat.random(in: 0...width)
        flakeNodes[index].y = height + CGFloat.random(in: 6...40)
        flakeNodes[index].vx = 0
        flakeNodes[index].phase = CGFloat.random(in: 0...(2 * .pi))
    }

    // MARK: - Frame Update

    func step(dt: Double) {
        let clampedDt = min(dt, 0.1)
        elapsedTime += clampedDt
        windPhase += clampedDt * 0.24
        if flurryRemaining > 0 {
            flurryRemaining = max(0, flurryRemaining - clampedDt)
        }

        let settings = AppSettings.shared
        guard settings.isEnabled else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if settings.showLights && settings.blinkMode != .steady {
            updateLights(mode: settings.blinkMode)
        }

        if settings.showCornerTree && isPrimaryScreen {
            updateCornerTreeOrnaments()
        }

        if settings.showSnow {
            updateSnow(dt: CGFloat(clampedDt), settings: settings)
        }

        updateTossedParticles(dt: CGFloat(clampedDt))

        if snowDirty && settings.accumulateSnow {
            rebuildBottomSnowPaths()
            snowDirty = false
        }

        if windowSnowDirty && settings.accumulateOnWindows {
            rebuildWindowSnowPaths()
            windowSnowDirty = false
        }

        // Keep shovel sprite synced with cursor even across multi-monitor transitions
        if isShovelMode, let win = self.window {
            let screenPt = NSEvent.mouseLocation
            if win.frame.contains(screenPt) {
                let localPt = CGPoint(x: screenPt.x - win.frame.origin.x, y: screenPt.y - win.frame.origin.y)
                shovelLayer.isHidden = false
                shovelLayer.position = localPt
            } else {
                shovelLayer.isHidden = true
            }
        }

        CATransaction.commit()
    }

    private func updateLights(mode: BlinkMode) {
        for bulb in bulbNodes {
            let brightness: Float
            var sparkleAlpha: Float = 0.0

            switch mode {
            case .steady:
                brightness = 0.94
            case .gentle:
                let wave = 0.5 + 0.5 * sin(elapsedTime * bulb.speed + bulb.phase)
                brightness = Float(0.38 + 0.62 * wave)
            case .twinkle:
                let base = 0.5 + 0.5 * sin(elapsedTime * bulb.speed * 1.3 + bulb.phase)
                let glint = pow(max(0, sin(elapsedTime * 3.1 + bulb.phase * 2.3)), 14.0)
                brightness = Float(min(1.0, 0.34 + 0.48 * base + 0.45 * glint))
                sparkleAlpha = Float(glint * 0.92)
            case .wave:
                let wave = 0.5 + 0.5 * sin(elapsedTime * 2.8 - bulb.normalizedX * 10.0)
                brightness = Float(0.24 + 0.76 * wave)
            case .alternating:
                let group = bulb.index % 2
                let wave = sin(elapsedTime * 2.2 + (group == 0 ? 0.0 : .pi))
                brightness = Float(0.22 + 0.78 * max(0, (wave + 1.0) * 0.5))
            }

            bulb.glowLayer.opacity = 0.16 + brightness * 0.76
            bulb.bodyLayer.opacity = 0.54 + brightness * 0.46
            bulb.sparkleLayer.opacity = sparkleAlpha
        }
    }

    private func updateCornerTreeOrnaments() {
        for node in treeOrnaments {
            let wave = 0.5 + 0.5 * sin(elapsedTime * node.speed + node.phase)
            node.glowLayer.opacity = Float(0.30 + 0.70 * wave)
        }
    }

    private func updateTossedParticles(dt: CGFloat) {
        for i in 0..<tossedParticles.count where tossedParticles[i].active {
            tossedParticles[i].life += dt
            if tossedParticles[i].life >= tossedParticles[i].maxLife {
                tossedParticles[i].active = false
                tossedParticles[i].layer.isHidden = true
                continue
            }

            tossedParticles[i].vy -= 380.0 * dt // Gravity arc
            tossedParticles[i].vx *= max(0.0, 1.0 - 1.8 * dt)
            tossedParticles[i].x += tossedParticles[i].vx * dt
            tossedParticles[i].y += tossedParticles[i].vy * dt

            let progress = tossedParticles[i].life / tossedParticles[i].maxLife
            tossedParticles[i].layer.position = CGPoint(x: tossedParticles[i].x, y: tossedParticles[i].y)
            tossedParticles[i].layer.opacity = Float(max(0, 1.0 - progress) * 0.92)
        }
    }

    private func updateSnow(dt: CGFloat, settings: AppSettings) {
        let width = bounds.width
        guard width > 0 else { return }

        let flurryBoost: CGFloat = flurryRemaining > 0 ? CGFloat(min(1.0, flurryRemaining / 1.2)) * 95.0 : 0.0
        let baseWind = settings.windStrength.baseWind
        let globalWind = CGFloat(sin(windPhase)) * baseWind + flurryBoost

        var cursorLocal: CGPoint? = nil
        if settings.cursorWind && !isShovelMode, let win = self.window {
            let screenPt = NSEvent.mouseLocation
            if win.frame.contains(screenPt) {
                cursorLocal = CGPoint(x: screenPt.x - win.frame.origin.x, y: screenPt.y - win.frame.origin.y)
            }
        }

        let bucketCount = snowHeights.count
        let accumulateBottom = settings.accumulateSnow
        let accumulateWindows = settings.accumulateOnWindows && !windowSnowOrder.isEmpty

        for i in 0..<flakeNodes.count {
            let prevY = flakeNodes[i].y
            flakeNodes[i].y -= flakeNodes[i].speedY * dt
            let sway = sin(CGFloat(elapsedTime) * flakeNodes[i].driftFreq + flakeNodes[i].phase) * flakeNodes[i].driftAmp

            if let cursor = cursorLocal {
                let dx = flakeNodes[i].x - cursor.x
                let dy = flakeNodes[i].y - cursor.y
                let distSq = dx * dx + dy * dy
                let radius: CGFloat = 92.0
                if distSq < radius * radius && distSq > 1.0 {
                    let dist = sqrt(distSq)
                    let strength = (1.0 - dist / radius) * 260.0 * dt
                    flakeNodes[i].vx += (dx / dist) * strength
                    flakeNodes[i].y += (dy / dist) * strength * 0.45
                }
            }

            flakeNodes[i].vx *= max(0.0, 1.0 - 3.5 * dt)
            flakeNodes[i].x += (sway + globalWind + flakeNodes[i].vx) * dt

            if flakeNodes[i].x < -16 {
                flakeNodes[i].x = width + 14
            } else if flakeNodes[i].x > width + 16 {
                flakeNodes[i].x = -14
            }

            var landed = false

            // Check landing on open windows' top edges
            if accumulateWindows {
                let fx = flakeNodes[i].x
                let fy = flakeNodes[i].y
                for id in windowSnowOrder {
                    guard let state = windowSnowStates[id] else { continue }
                    guard fx >= state.minX && fx <= state.maxX else { continue }

                    let bucket = max(0, min(state.heights.count - 1, Int((fx - state.minX) / windowBucketWidth)))
                    let surfaceY = state.topY + state.heights[bucket]

                    // Only land if flake crossed the top surface from above
                    if prevY >= state.topY - 3.0 && fy <= surfaceY && prevY >= surfaceY - 8.0 {
                        // Verify x is in an exposed (unoccluded) range
                        let isExposed = state.visibleRanges.contains { fx >= $0.0 && fx <= $0.1 }
                        if isExposed {
                            depositWindowSnow(windowID: id, bucket: bucket, flakeSize: flakeNodes[i].size)
                            respawnFlake(at: i)
                            landed = true
                            break
                        }
                    }
                }
            }

            // Check landing on bottom snowbank
            if !landed {
                let bucket = max(0, min(bucketCount - 1, Int(flakeNodes[i].x / bucketWidth)))
                let groundY = accumulateBottom ? snowHeights[bucket] : 0.0

                if flakeNodes[i].y <= groundY {
                    if accumulateBottom {
                        depositBottomSnow(at: bucket, flakeSize: flakeNodes[i].size)
                    }
                    respawnFlake(at: i)
                }
            }

            flakeNodes[i].layer.position = CGPoint(x: flakeNodes[i].x, y: flakeNodes[i].y)

            if flakeNodes[i].isCrystal {
                flakeNodes[i].angle += flakeNodes[i].rotSpeed * dt
                flakeNodes[i].layer.setAffineTransform(CGAffineTransform(rotationAngle: flakeNodes[i].angle))
            }
        }
    }

    // MARK: - Snow Deposition & Path Building

    private func depositBottomSnow(at bucket: Int, flakeSize: CGFloat) {
        let count = snowHeights.count
        guard count > 2 else { return }

        // Generous snow accumulation (more than 2x faster & deeper!)
        let amount = (flakeSize / 9.0) * 1.95
        let spread: [CGFloat] = [0.16, 0.42, 0.76, 1.0, 0.76, 0.42, 0.16]
        let half = spread.count / 2

        for offset in -half...half {
            let idx = bucket + offset
            if idx >= 0 && idx < count {
                let current = snowHeights[idx]
                let headroom = max(0, 1.0 - (current / maxSnowHeight))
                let delta = amount * spread[offset + half] * (0.28 + 0.72 * headroom)
                snowHeights[idx] = min(maxSnowHeight, current + delta)
            }
        }

        let minIdx = max(1, bucket - half - 2)
        let maxIdx = min(count - 2, bucket + half + 2)
        let maxSlope: CGFloat = 2.2
        for i in minIdx...maxIdx {
            let h = snowHeights[i]
            let left = snowHeights[i - 1]
            let right = snowHeights[i + 1]
            if h - left > maxSlope {
                let t = (h - left - maxSlope) * 0.30
                snowHeights[i] -= t
                snowHeights[i - 1] += t
            }
            if h - right > maxSlope {
                let t = (h - right - maxSlope) * 0.30
                snowHeights[i] -= t
                snowHeights[i + 1] += t
            }
        }

        hasAccumulatedSnow = true
        snowDirty = true
        snowBankContainer.isHidden = false
    }

    private func depositWindowSnow(windowID: Int, bucket: Int, flakeSize: CGFloat) {
        guard var state = windowSnowStates[windowID] else { return }
        let count = state.heights.count
        guard count > 2 else { return }

        let amount = (flakeSize / 9.5) * 1.65
        let spread: [CGFloat] = [0.22, 0.62, 1.0, 0.62, 0.22]
        let half = spread.count / 2

        for offset in -half...half {
            let idx = bucket + offset
            if idx >= 0 && idx < count {
                // Smoothly taper snow near left & right corners of the window
                let edgeDist = min(idx, count - 1 - idx)
                let edgeFactor: CGFloat = min(1.0, CGFloat(edgeDist + 1) / 4.0)
                let localMax = maxWindowSnowHeight * edgeFactor

                let current = state.heights[idx]
                let headroom = max(0, 1.0 - (current / max(1, localMax)))
                let delta = amount * spread[offset + half] * edgeFactor * (0.30 + 0.70 * headroom)
                state.heights[idx] = min(localMax, current + delta)
            }
        }

        let minIdx = max(1, bucket - half - 1)
        let maxIdx = min(count - 2, bucket + half + 1)
        let maxSlope: CGFloat = 1.6
        for i in minIdx...maxIdx {
            let h = state.heights[i]
            let left = state.heights[i - 1]
            let right = state.heights[i + 1]
            if h - left > maxSlope {
                let t = (h - left - maxSlope) * 0.30
                state.heights[i] -= t
                state.heights[i - 1] += t
            }
            if h - right > maxSlope {
                let t = (h - right - maxSlope) * 0.30
                state.heights[i] -= t
                state.heights[i + 1] += t
            }
        }

        state.hasSnow = true
        state.pathDirty = true
        windowSnowStates[windowID] = state
        windowSnowDirty = true
    }

    private func rebuildBottomSnowPaths() {
        let count = snowHeights.count
        guard count > 2 else { return }

        let backPath = CGMutablePath()
        let fillPath = CGMutablePath()
        let rimPath = CGMutablePath()

        backPath.move(to: CGPoint(x: 0, y: 0))
        backPath.addLine(to: CGPoint(x: 0, y: snowHeights[0] * 1.12))

        fillPath.move(to: CGPoint(x: 0, y: 0))
        fillPath.addLine(to: CGPoint(x: 0, y: snowHeights[0]))
        rimPath.move(to: CGPoint(x: 0, y: snowHeights[0]))

        for i in 1..<count {
            let prevX = CGFloat(i - 1) * bucketWidth
            let prevY = snowHeights[i - 1]
            let currX = CGFloat(i) * bucketWidth
            let currY = snowHeights[i]
            let midX = (prevX + currX) * 0.5
            let midY = (prevY + currY) * 0.5

            fillPath.addQuadCurve(to: CGPoint(x: midX, y: midY), control: CGPoint(x: prevX, y: prevY))
            rimPath.addQuadCurve(to: CGPoint(x: midX, y: midY), control: CGPoint(x: prevX, y: prevY))

            let backPrevY = min(maxSnowHeight + 8, prevY * 1.12 + (prevY > 1 ? 3.0 : 0))
            let backMidY = min(maxSnowHeight + 8, midY * 1.12 + (midY > 1 ? 3.0 : 0))
            backPath.addQuadCurve(to: CGPoint(x: midX, y: backMidY), control: CGPoint(x: prevX, y: backPrevY))
        }

        let lastX = CGFloat(count - 1) * bucketWidth
        let lastY = snowHeights[count - 1]
        fillPath.addLine(to: CGPoint(x: lastX, y: lastY))
        fillPath.addLine(to: CGPoint(x: bounds.width, y: 0))
        fillPath.closeSubpath()

        backPath.addLine(to: CGPoint(x: lastX, y: lastY * 1.12))
        backPath.addLine(to: CGPoint(x: bounds.width, y: 0))
        backPath.closeSubpath()

        rimPath.addLine(to: CGPoint(x: lastX, y: lastY))

        snowBackLayer.path = backPath
        snowFillLayer.path = fillPath
        snowRimLayer.path = rimPath
    }

    private func rebuildWindowSnowPaths() {
        for id in windowSnowOrder {
            guard var state = windowSnowStates[id], state.pathDirty else { continue }
            state.pathDirty = false

            guard state.hasSnow, state.heights.count > 2 else {
                state.backLayer.path = nil
                state.fillLayer.path = nil
                state.rimLayer.path = nil
                windowSnowStates[id] = state
                continue
            }

            let count = state.heights.count
            let backPath = CGMutablePath()
            let fillPath = CGMutablePath()
            let rimPath = CGMutablePath()

            for (rangeMin, rangeMax) in state.visibleRanges {
                let startB = max(0, Int(floor((rangeMin - state.minX) / windowBucketWidth)))
                let endB = min(count - 1, Int(ceil((rangeMax - state.minX) / windowBucketWidth)))
                guard endB - startB >= 2 else { continue }

                var maxH: CGFloat = 0
                for b in startB...endB {
                    if state.heights[b] > maxH { maxH = state.heights[b] }
                }
                guard maxH > 0.4 else { continue }

                // Coordinates are local to state.container (origin at state.minX, state.topY - 1)
                let relRangeMin = rangeMin - state.minX
                let relRangeMax = rangeMax - state.minX
                let xStart = max(relRangeMin, CGFloat(startB) * windowBucketWidth)
                let xEnd = min(relRangeMax, CGFloat(endB) * windowBucketWidth)

                fillPath.move(to: CGPoint(x: xStart, y: 0))
                backPath.move(to: CGPoint(x: xStart, y: 0))
                rimPath.move(to: CGPoint(x: xStart, y: state.heights[startB]))

                for b in (startB + 1)...endB {
                    let prevX = max(relRangeMin, min(relRangeMax, CGFloat(b - 1) * windowBucketWidth))
                    let currX = max(relRangeMin, min(relRangeMax, CGFloat(b) * windowBucketWidth))
                    let prevH = state.heights[b - 1]
                    let currH = state.heights[b]

                    let midX = (prevX + currX) * 0.5
                    let midH = (prevH + currH) * 0.5

                    fillPath.addQuadCurve(
                        to: CGPoint(x: midX, y: midH),
                        control: CGPoint(x: prevX, y: prevH)
                    )
                    rimPath.addQuadCurve(
                        to: CGPoint(x: midX, y: midH),
                        control: CGPoint(x: prevX, y: prevH)
                    )

                    let backPrevH = prevH > 0.5 ? prevH * 1.15 + 1.5 : 0
                    let backMidH = midH > 0.5 ? midH * 1.15 + 1.5 : 0
                    backPath.addQuadCurve(
                        to: CGPoint(x: midX, y: backMidH),
                        control: CGPoint(x: prevX, y: backPrevH)
                    )
                }

                fillPath.addLine(to: CGPoint(x: xEnd, y: 0))
                fillPath.closeSubpath()

                backPath.addLine(to: CGPoint(x: xEnd, y: 0))
                backPath.closeSubpath()
            }

            state.backLayer.path = backPath
            state.fillLayer.path = fillPath
            state.rimLayer.path = rimPath
            windowSnowStates[id] = state
        }
    }
}
