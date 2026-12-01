# 🎄 Christmas Decoration (macOS)

A lightweight, energy-efficient native macOS menu bar app that turns your desktop into a cozy winter holiday scene — featuring glowing Christmas lights, a pine garland, translucent icicles, falling crystal snowflakes, snowdrifts at the bottom of the screen and on top of open windows, and an interactive snow shovel mode.

## ✨ Features

- **Christmas Lights & Pine Garland** — glowing glass bulbs draped along a spruce garland with holly berries and delicate icicles right below your menu bar (multi-display support included).
- **5 Light Color Palettes** — *Classic Multicolor*, *Warm White (Hygge)*, *Winter Ice*, *Pastel Candy*, and *Crimson & Gold*.
- **5 Lighting Modes** — *Gentle Breathing*, *Twinkling Sparkle*, *Christmas Wave*, *Alternating*, and *Steady Glow (Most Efficient)*.
- **Falling Snow & Deep Snowdrifts** — rotating 6-pointed crystal snowflakes paired with soft background bokeh flakes, configurable wind strength, and gentle cursor snow breeze.
- **Snow on Open Windows** — snow lands and builds up on the top edges of visible open windows and moves smoothly with them as you drag (adaptive 60 FPS tracking during window drags, no Accessibility permission required).
- **🧹 Interactive Snow Shovel Mode (`⌘L`)** — turn your cursor into a snow shovel and sweep snowdrifts off the bottom of the screen and off open windows, tossing snow puffs into the air.
- **Corner Christmas Tree** — a small frosted spruce tree with twinkling ornaments and a glowing golden star in the bottom-right corner.
- **Christmas Eve Countdown** — displayed right at the top of the menu bar dropdown (`❄️`).
- **Energy-Efficient by Design** — built with GPU-composited `CALayer` sublayers and pre-rendered sprites (~1–2% CPU during normal use), automatically throttles in Low Power Mode, and drops to **0% CPU** when paused, locked, or asleep.
- **Easy Control** — pause with one click (`⌘P`), toggle Launch at Login, or quit completely (`⌘Q`) with zero background processes left behind.

## 🛠 Requirements

- **macOS 13.0 (Ventura)** or later
- To build from source: **Xcode Command Line Tools** (`xcode-select --install`)

## 🚀 Build & Run from Source

```bash
git clone https://github.com/Vcoin2452/christmas-decoration.git
cd christmas-decoration
./build.sh
open build/ChristmasDecoration.app
```

To install permanently, drag `build/ChristmasDecoration.app` into your `/Applications` folder.

## 📦 Running a Downloaded Release (GitHub Releases)

If you download a pre-built `.zip` from **Releases**, macOS Gatekeeper may block the first launch because the app is ad-hoc signed rather than notarized with a paid Apple Developer certificate. After unzipping, clear the quarantine attribute in Terminal:

```bash
xattr -cr ChristmasDecoration.app
open ChristmasDecoration.app
```

## ⌨️ Controls & Shortcuts

The app lives in the macOS menu bar under the snowflake icon (`❄️`) and is 100% click-through during normal use.

| Shortcut / Action | Description |
| --- | --- |
| `⌘P` | Pause / Resume decoration |
| `⌘L` | Toggle Snow Shovel Mode |
| `Esc` / Right-click | Exit Snow Shovel Mode immediately |
| `⌘B` | Trigger a short snow flurry |
| `⌘K` | Clear all accumulated snow |
| `⌘Q` | Quit completely |

## 📁 Project Structure

```text
├── Sources/
│   ├── main.swift           # App entry point
│   ├── AppDelegate.swift    # Menu bar UI, controls, and Christmas countdown
│   ├── OverlayManager.swift # Multi-display overlay windows & adaptive FPS timer
│   ├── DecorationView.swift # GPU-composited layers (lights, snow, drifts, shovel)
│   ├── SpriteCache.swift    # Pre-rendered sprites (bulbs, crystals, garland, shovel)
│   ├── WindowTracker.swift  # Tracks exposed top ledges of open windows
│   └── Settings.swift       # Preferences & UserDefaults persistence
├── Resources/
│   └── Info.plist           # macOS app bundle metadata
└── build.sh                 # Zero-dependency Swift build & bundle script
```
