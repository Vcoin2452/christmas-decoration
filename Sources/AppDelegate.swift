import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var overlayManager: OverlayManager!

    private var countdownItem: NSMenuItem!
    private var toggleEnabledItem: NSMenuItem!
    private var lightsItem: NSMenuItem!
    private var garlandItem: NSMenuItem!
    private var iciclesItem: NSMenuItem!
    private var cornerTreeItem: NSMenuItem!
    private var snowItem: NSMenuItem!
    private var accumulateItem: NSMenuItem!
    private var accumulateWindowsItem: NSMenuItem!
    private var cursorWindItem: NSMenuItem!
    private var shovelItem: NSMenuItem!
    private var launchAtLoginItem: NSMenuItem!

    private var styleItems: [LightStyle: NSMenuItem] = [:]
    private var blinkItems: [BlinkMode: NSMenuItem] = [:]
    private var densityItems: [SnowDensity: NSMenuItem] = [:]
    private var windItems: [WindStrength: NSMenuItem] = [:]
    private var opacityItems: [OpacityLevel: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        overlayManager = OverlayManager()
        overlayManager.onShovelModeChanged = { [weak self] _ in
            self?.refreshMenuState()
        }

        AppSettings.shared.onChange = { [weak self] in
            self?.overlayManager.applySettings()
            self?.refreshMenuState()
        }

        setupStatusBar()
        refreshMenuState()
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlayManager.shutdown()
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateCountdownTitle()
        refreshLaunchAtLoginState()
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()

        let menu = NSMenu()
        menu.delegate = self

        // Festive countdown header
        countdownItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        countdownItem.isEnabled = false
        menu.addItem(countdownItem)
        updateCountdownTitle()

        toggleEnabledItem = NSMenuItem(
            title: "Pause Decoration",
            action: #selector(toggleEnabled),
            keyEquivalent: "p"
        )
        toggleEnabledItem.target = self
        menu.addItem(toggleEnabledItem)

        menu.addItem(.separator())

        // Decorative element toggles
        lightsItem = makeToggleItem("Christmas Lights", action: #selector(toggleLights))
        garlandItem = makeToggleItem("Pine Garland", action: #selector(toggleGarland))
        iciclesItem = makeToggleItem("Icicles", action: #selector(toggleIcicles))
        cornerTreeItem = makeToggleItem("Corner Christmas Tree", action: #selector(toggleCornerTree))
        snowItem = makeToggleItem("Falling Snow", action: #selector(toggleSnow))
        accumulateItem = makeToggleItem("Snow Accumulation (Bottom)", action: #selector(toggleAccumulate))
        accumulateWindowsItem = makeToggleItem("Snow Accumulation (Windows)", action: #selector(toggleAccumulateWindows))
        cursorWindItem = makeToggleItem("Cursor Snow Breeze", action: #selector(toggleCursorWind))

        [lightsItem, garlandItem, iciclesItem, cornerTreeItem, snowItem, accumulateItem, accumulateWindowsItem, cursorWindItem].forEach {
            menu.addItem($0!)
        }

        menu.addItem(.separator())

        // Submenu: Light style
        let styleMenuItem = NSMenuItem(title: "Light Colors", action: nil, keyEquivalent: "")
        let styleMenu = NSMenu()
        for style in LightStyle.allCases {
            let item = NSMenuItem(title: style.displayName, action: #selector(selectStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            styleMenu.addItem(item)
            styleItems[style] = item
        }
        styleMenuItem.submenu = styleMenu
        menu.addItem(styleMenuItem)

        // Submenu: Blink mode
        let blinkMenuItem = NSMenuItem(title: "Lighting Mode", action: nil, keyEquivalent: "")
        let blinkMenu = NSMenu()
        for mode in BlinkMode.allCases {
            let item = NSMenuItem(title: mode.displayName, action: #selector(selectBlinkMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            blinkMenu.addItem(item)
            blinkItems[mode] = item
        }
        blinkMenuItem.submenu = blinkMenu
        menu.addItem(blinkMenuItem)

        // Submenu: Snow density
        let densityMenuItem = NSMenuItem(title: "Snowfall Density", action: nil, keyEquivalent: "")
        let densityMenu = NSMenu()
        for density in SnowDensity.allCases {
            let item = NSMenuItem(title: density.displayName, action: #selector(selectDensity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = density.rawValue
            densityMenu.addItem(item)
            densityItems[density] = item
        }
        densityMenuItem.submenu = densityMenu
        menu.addItem(densityMenuItem)

        // Submenu: Wind strength
        let windMenuItem = NSMenuItem(title: "Wind Strength", action: nil, keyEquivalent: "")
        let windMenu = NSMenu()
        for wind in WindStrength.allCases {
            let item = NSMenuItem(title: wind.displayName, action: #selector(selectWind(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = wind.rawValue
            windMenu.addItem(item)
            windItems[wind] = item
        }
        windMenuItem.submenu = windMenu
        menu.addItem(windMenuItem)

        // Submenu: Opacity
        let opacityMenuItem = NSMenuItem(title: "Opacity", action: nil, keyEquivalent: "")
        let opacityMenu = NSMenu()
        for level in OpacityLevel.allCases {
            let item = NSMenuItem(title: level.displayName, action: #selector(selectOpacity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = level.rawValue
            opacityMenu.addItem(item)
            opacityItems[level] = item
        }
        opacityMenuItem.submenu = opacityMenu
        menu.addItem(opacityMenuItem)

        menu.addItem(.separator())

        // Interactive actions
        shovelItem = NSMenuItem(
            title: "Snow Shovel Mode",
            action: #selector(toggleShovelMode),
            keyEquivalent: "l"
        )
        shovelItem.target = self
        menu.addItem(shovelItem)

        let flurryItem = NSMenuItem(
            title: "Trigger Snow Flurry",
            action: #selector(triggerFlurry),
            keyEquivalent: "b"
        )
        flurryItem.target = self
        menu.addItem(flurryItem)

        let clearSnowItem = NSMenuItem(
            title: "Clear Accumulated Snow",
            action: #selector(clearSnow),
            keyEquivalent: "k"
        )
        clearSnowItem.target = self
        menu.addItem(clearSnowItem)

        menu.addItem(.separator())

        // Launch at login
        launchAtLoginItem = makeToggleItem("Launch at Login", action: #selector(toggleLaunchAtLogin))
        menu.addItem(launchAtLoginItem)

        // Quit completely
        let quitItem = NSMenuItem(
            title: "Quit Completely",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func makeToggleItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func updateCountdownTitle() {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let year = cal.component(.year, from: now)

        var comps = DateComponents(year: year, month: 12, day: 24)
        var target = cal.date(from: comps) ?? now
        if target < todayStart {
            comps.year = year + 1
            target = cal.date(from: comps) ?? now
        }

        let days = cal.dateComponents([.day], from: todayStart, to: target).day ?? 0
        let text: String
        switch days {
        case 0:
            text = "🎁 It's Christmas Eve! Merry Christmas"
        case 1:
            text = "🎄 1 day until Christmas Eve!"
        default:
            text = "🎄 \(days) days until Christmas Eve"
        }
        countdownItem.title = text
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let enabled = AppSettings.shared.isEnabled
        let symbolName = enabled ? "snowflake" : "snowflake.slash"
        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Christmas Decoration") {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.title = enabled ? "❄️" : "○"
        }
        button.alphaValue = enabled ? 1.0 : 0.45
    }

    private func refreshLaunchAtLoginState() {
        if #available(macOS 13.0, *) {
            launchAtLoginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        } else {
            launchAtLoginItem.isHidden = true
        }
    }

    private func refreshMenuState() {
        let s = AppSettings.shared
        updateStatusIcon()

        toggleEnabledItem.title = s.isEnabled ? "Pause Decoration" : "Resume Decoration"
        lightsItem.state = s.showLights ? .on : .off
        garlandItem.state = s.showGarland ? .on : .off
        iciclesItem.state = s.showIcicles ? .on : .off
        cornerTreeItem.state = s.showCornerTree ? .on : .off
        snowItem.state = s.showSnow ? .on : .off
        accumulateItem.state = s.accumulateSnow ? .on : .off
        accumulateItem.isEnabled = s.showSnow
        accumulateWindowsItem.state = s.accumulateOnWindows ? .on : .off
        accumulateWindowsItem.isEnabled = s.showSnow
        cursorWindItem.state = s.cursorWind ? .on : .off
        cursorWindItem.isEnabled = s.showSnow
        shovelItem.state = overlayManager.isShovelMode ? .on : .off
        shovelItem.title = overlayManager.isShovelMode ? "Exit Snow Shovel Mode" : "Snow Shovel Mode"

        for (style, item) in styleItems { item.state = (style == s.lightStyle) ? .on : .off }
        for (mode, item) in blinkItems { item.state = (mode == s.blinkMode) ? .on : .off }
        for (density, item) in densityItems { item.state = (density == s.snowDensity) ? .on : .off }
        for (wind, item) in windItems { item.state = (wind == s.windStrength) ? .on : .off }
        for (level, item) in opacityItems { item.state = (level == s.opacityLevel) ? .on : .off }

        refreshLaunchAtLoginState()
    }

    @objc private func toggleEnabled() { AppSettings.shared.isEnabled.toggle() }
    @objc private func toggleLights() { AppSettings.shared.showLights.toggle() }
    @objc private func toggleGarland() { AppSettings.shared.showGarland.toggle() }
    @objc private func toggleIcicles() { AppSettings.shared.showIcicles.toggle() }
    @objc private func toggleCornerTree() { AppSettings.shared.showCornerTree.toggle() }
    @objc private func toggleSnow() { AppSettings.shared.showSnow.toggle() }
    @objc private func toggleAccumulate() { AppSettings.shared.accumulateSnow.toggle() }
    @objc private func toggleAccumulateWindows() { AppSettings.shared.accumulateOnWindows.toggle() }
    @objc private func toggleCursorWind() { AppSettings.shared.cursorWind.toggle() }
    @objc private func toggleShovelMode() { overlayManager.toggleShovelMode() }

    @objc private func selectStyle(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let style = LightStyle(rawValue: raw) {
            AppSettings.shared.lightStyle = style
        }
    }

    @objc private func selectBlinkMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = BlinkMode(rawValue: raw) {
            AppSettings.shared.blinkMode = mode
        }
    }

    @objc private func selectDensity(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let density = SnowDensity(rawValue: raw) {
            AppSettings.shared.snowDensity = density
        }
    }

    @objc private func selectWind(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let wind = WindStrength(rawValue: raw) {
            AppSettings.shared.windStrength = wind
        }
    }

    @objc private func selectOpacity(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let level = OpacityLevel(rawValue: raw) {
            AppSettings.shared.opacityLevel = level
        }
    }

    @objc private func triggerFlurry() {
        overlayManager.triggerFlurry()
    }

    @objc private func clearSnow() {
        overlayManager.clearSnow()
    }

    @objc private func toggleLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch {
                NSSound.beep()
            }
            refreshLaunchAtLoginState()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
