import AppKit
import Foundation

enum LightStyle: String, CaseIterable {
    case classic = "classic"
    case warmWhite = "warmWhite"
    case winterIce = "winterIce"
    case pastelCandy = "pastelCandy"
    case crimsonGold = "crimsonGold"

    var displayName: String {
        switch self {
        case .classic: return "Classic Multicolor"
        case .warmWhite: return "Warm White (Hygge)"
        case .winterIce: return "Winter Ice"
        case .pastelCandy: return "Pastel Candy"
        case .crimsonGold: return "Crimson & Gold"
        }
    }

    var colors: [NSColor] {
        switch self {
        case .classic:
            return [
                NSColor(srgbRed: 1.00, green: 0.22, blue: 0.24, alpha: 1.0), // Ruby red
                NSColor(srgbRed: 1.00, green: 0.78, blue: 0.20, alpha: 1.0), // Warm gold
                NSColor(srgbRed: 0.18, green: 0.88, blue: 0.44, alpha: 1.0), // Emerald
                NSColor(srgbRed: 0.24, green: 0.60, blue: 1.00, alpha: 1.0), // Sapphire
                NSColor(srgbRed: 1.00, green: 0.48, blue: 0.14, alpha: 1.0)  // Warm amber
            ]
        case .warmWhite:
            return [
                NSColor(srgbRed: 1.00, green: 0.91, blue: 0.70, alpha: 1.0),
                NSColor(srgbRed: 1.00, green: 0.82, blue: 0.48, alpha: 1.0),
                NSColor(srgbRed: 1.00, green: 0.96, blue: 0.84, alpha: 1.0)
            ]
        case .winterIce:
            return [
                NSColor(srgbRed: 0.52, green: 0.84, blue: 1.00, alpha: 1.0),
                NSColor(srgbRed: 0.94, green: 0.98, blue: 1.00, alpha: 1.0),
                NSColor(srgbRed: 0.30, green: 0.68, blue: 1.00, alpha: 1.0),
                NSColor(srgbRed: 0.76, green: 0.92, blue: 1.00, alpha: 1.0)
            ]
        case .pastelCandy:
            return [
                NSColor(srgbRed: 1.00, green: 0.56, blue: 0.72, alpha: 1.0), // Rose pink
                NSColor(srgbRed: 0.54, green: 0.94, blue: 0.80, alpha: 1.0), // Mint
                NSColor(srgbRed: 0.78, green: 0.64, blue: 1.00, alpha: 1.0), // Lavender
                NSColor(srgbRed: 1.00, green: 0.84, blue: 0.52, alpha: 1.0)  // Soft gold
            ]
        case .crimsonGold:
            return [
                NSColor(srgbRed: 0.96, green: 0.16, blue: 0.22, alpha: 1.0), // Deep crimson
                NSColor(srgbRed: 1.00, green: 0.80, blue: 0.26, alpha: 1.0), // Rich gold
                NSColor(srgbRed: 1.00, green: 0.92, blue: 0.66, alpha: 1.0)  // Champagne
            ]
        }
    }
}

enum BlinkMode: String, CaseIterable {
    case gentle = "gentle"
    case twinkle = "twinkle"
    case wave = "wave"
    case alternating = "alternating"
    case steady = "steady"

    var displayName: String {
        switch self {
        case .gentle: return "Gentle Breathing"
        case .twinkle: return "Twinkling Sparkle"
        case .wave: return "Christmas Wave"
        case .alternating: return "Alternating"
        case .steady: return "Steady Glow (Most Efficient)"
        }
    }
}

enum SnowDensity: String, CaseIterable {
    case light = "light"
    case medium = "medium"
    case heavy = "heavy"

    var displayName: String {
        switch self {
        case .light: return "Light"
        case .medium: return "Medium"
        case .heavy: return "Blizzard"
        }
    }

    var flakeCount: Int {
        switch self {
        case .light: return 34
        case .medium: return 68
        case .heavy: return 118
        }
    }
}

enum WindStrength: String, CaseIterable {
    case calm = "calm"
    case breeze = "breeze"
    case gusty = "gusty"

    var displayName: String {
        switch self {
        case .calm: return "Calm"
        case .breeze: return "Gentle Breeze"
        case .gusty: return "Winter Gusts"
        }
    }

    var baseWind: CGFloat {
        switch self {
        case .calm: return 4.0
        case .breeze: return 18.0
        case .gusty: return 48.0
        }
    }
}

enum OpacityLevel: String, CaseIterable {
    case subtle = "subtle"
    case balanced = "balanced"
    case full = "full"

    var displayName: String {
        switch self {
        case .subtle: return "Subtle (55%)"
        case .balanced: return "Balanced (80%)"
        case .full: return "Full (100%)"
        }
    }

    var alpha: Float {
        switch self {
        case .subtle: return 0.55
        case .balanced: return 0.80
        case .full: return 1.00
        }
    }
}

final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let showLights = "showLights"
        static let showGarland = "showGarland"
        static let showIcicles = "showIcicles"
        static let showCornerTree = "showCornerTree"
        static let showSnow = "showSnow"
        static let accumulateSnow = "accumulateSnow"
        static let accumulateOnWindows = "accumulateOnWindows"
        static let cursorWind = "cursorWind"
        static let lightStyle = "lightStyle"
        static let blinkMode = "blinkMode"
        static let snowDensity = "snowDensity"
        static let windStrength = "windStrength"
        static let opacityLevel = "opacityLevel"
    }

    var onChange: (() -> Void)?

    var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Keys.isEnabled); onChange?() }
    }
    var showLights: Bool {
        didSet { defaults.set(showLights, forKey: Keys.showLights); onChange?() }
    }
    var showGarland: Bool {
        didSet { defaults.set(showGarland, forKey: Keys.showGarland); onChange?() }
    }
    var showIcicles: Bool {
        didSet { defaults.set(showIcicles, forKey: Keys.showIcicles); onChange?() }
    }
    var showCornerTree: Bool {
        didSet { defaults.set(showCornerTree, forKey: Keys.showCornerTree); onChange?() }
    }
    var showSnow: Bool {
        didSet { defaults.set(showSnow, forKey: Keys.showSnow); onChange?() }
    }
    var accumulateSnow: Bool {
        didSet { defaults.set(accumulateSnow, forKey: Keys.accumulateSnow); onChange?() }
    }
    var accumulateOnWindows: Bool {
        didSet { defaults.set(accumulateOnWindows, forKey: Keys.accumulateOnWindows); onChange?() }
    }
    var cursorWind: Bool {
        didSet { defaults.set(cursorWind, forKey: Keys.cursorWind); onChange?() }
    }
    var lightStyle: LightStyle {
        didSet { defaults.set(lightStyle.rawValue, forKey: Keys.lightStyle); onChange?() }
    }
    var blinkMode: BlinkMode {
        didSet { defaults.set(blinkMode.rawValue, forKey: Keys.blinkMode); onChange?() }
    }
    var snowDensity: SnowDensity {
        didSet { defaults.set(snowDensity.rawValue, forKey: Keys.snowDensity); onChange?() }
    }
    var windStrength: WindStrength {
        didSet { defaults.set(windStrength.rawValue, forKey: Keys.windStrength); onChange?() }
    }
    var opacityLevel: OpacityLevel {
        didSet { defaults.set(opacityLevel.rawValue, forKey: Keys.opacityLevel); onChange?() }
    }

    private init() {
        defaults.register(defaults: [
            Keys.isEnabled: true,
            Keys.showLights: true,
            Keys.showGarland: true,
            Keys.showIcicles: true,
            Keys.showCornerTree: true,
            Keys.showSnow: true,
            Keys.accumulateSnow: true,
            Keys.accumulateOnWindows: true,
            Keys.cursorWind: true,
            Keys.lightStyle: LightStyle.classic.rawValue,
            Keys.blinkMode: BlinkMode.gentle.rawValue,
            Keys.snowDensity: SnowDensity.medium.rawValue,
            Keys.windStrength: WindStrength.breeze.rawValue,
            Keys.opacityLevel: OpacityLevel.full.rawValue
        ])

        self.isEnabled = defaults.bool(forKey: Keys.isEnabled)
        self.showLights = defaults.bool(forKey: Keys.showLights)
        self.showGarland = defaults.bool(forKey: Keys.showGarland)
        self.showIcicles = defaults.bool(forKey: Keys.showIcicles)
        self.showCornerTree = defaults.bool(forKey: Keys.showCornerTree)
        self.showSnow = defaults.bool(forKey: Keys.showSnow)
        self.accumulateSnow = defaults.bool(forKey: Keys.accumulateSnow)
        self.accumulateOnWindows = defaults.bool(forKey: Keys.accumulateOnWindows)
        self.cursorWind = defaults.bool(forKey: Keys.cursorWind)
        self.lightStyle = LightStyle(rawValue: defaults.string(forKey: Keys.lightStyle) ?? "") ?? .classic
        self.blinkMode = BlinkMode(rawValue: defaults.string(forKey: Keys.blinkMode) ?? "") ?? .gentle
        self.snowDensity = SnowDensity(rawValue: defaults.string(forKey: Keys.snowDensity) ?? "") ?? .medium
        self.windStrength = WindStrength(rawValue: defaults.string(forKey: Keys.windStrength) ?? "") ?? .breeze
        self.opacityLevel = OpacityLevel(rawValue: defaults.string(forKey: Keys.opacityLevel) ?? "") ?? .full
    }

    var needsAnimation: Bool {
        guard isEnabled else { return false }
        if showSnow { return true }
        if showLights && blinkMode != .steady { return true }
        if showCornerTree { return true }
        return false
    }
}
