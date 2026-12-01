import AppKit
import CoreGraphics

struct WindowLedge {
    let windowID: Int
    let minX: CGFloat
    let maxX: CGFloat
    let topY: CGFloat
    /// Exposed horizontal intervals in Cocoa global X coordinates (not covered by front windows)
    let visibleRanges: [(CGFloat, CGFloat)]
}

/// Lightweight tracker for visible open macOS windows using CGWindowListCopyWindowInfo.
/// Does not require Accessibility or Screen Recording permissions.
final class WindowTracker {
    private static let ignoredOwners: Set<String> = [
        "Dock",
        "Window Server",
        "Wallpaper",
        "Control Center",
        "Notification Center",
        "Spotlight"
    ]

    static func fetchVisibleLedges() -> [WindowLedge] {
        guard let primaryScreen = NSScreen.screens.first else { return [] }
        let primaryHeight = primaryScreen.frame.height
        let ownPID = ProcessInfo.processInfo.processIdentifier

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        var occluders: [CGRect] = []
        var ledges: [WindowLedge] = []

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID else { continue }
            guard let windowID = info[kCGWindowNumber as String] as? Int else { continue }

            if let owner = info[kCGWindowOwnerName as String] as? String, ignoredOwners.contains(owner) {
                continue
            }

            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1.0
            guard alpha > 0.1 else { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }

            guard cgRect.width >= 140, cgRect.height >= 80 else { continue }

            // Convert CG top-left origin to Cocoa bottom-left origin
            let cocoaX = cgRect.origin.x
            let cocoaTopY = primaryHeight - cgRect.origin.y
            let cocoaBottomY = primaryHeight - (cgRect.origin.y + cgRect.height)
            let cocoaRect = CGRect(x: cocoaX, y: cocoaBottomY, width: cgRect.width, height: cgRect.height)

            // Inset slightly from rounded window corners (10pt)
            let ledgeMinX = cocoaRect.minX + 10.0
            let ledgeMaxX = cocoaRect.maxX - 10.0

            // Subtract any front window rectangles that cover this top edge
            var exposed: [(CGFloat, CGFloat)] = [(ledgeMinX, ledgeMaxX)]
            for occ in occluders {
                if occ.minY <= cocoaTopY + 3.0 && occ.maxY >= cocoaTopY - 6.0 {
                    exposed = subtractInterval(from: exposed, cutMin: occ.minX, cutMax: occ.maxX)
                    if exposed.isEmpty { break }
                }
            }

            // Keep only meaningful exposed spans
            let validRanges = exposed.filter { ($0.1 - $0.0) >= 36.0 }
            if !validRanges.isEmpty {
                ledges.append(WindowLedge(
                    windowID: windowID,
                    minX: ledgeMinX,
                    maxX: ledgeMaxX,
                    topY: cocoaTopY,
                    visibleRanges: validRanges
                ))
            }

            occluders.append(cocoaRect)
        }

        return ledges
    }

    private static func subtractInterval(
        from ranges: [(CGFloat, CGFloat)],
        cutMin: CGFloat,
        cutMax: CGFloat
    ) -> [(CGFloat, CGFloat)] {
        var result: [(CGFloat, CGFloat)] = []
        for (a, b) in ranges {
            if cutMax <= a || cutMin >= b {
                result.append((a, b))
            } else {
                if cutMin > a {
                    result.append((a, cutMin))
                }
                if cutMax < b {
                    result.append((cutMax, b))
                }
            }
        }
        return result
    }
}
