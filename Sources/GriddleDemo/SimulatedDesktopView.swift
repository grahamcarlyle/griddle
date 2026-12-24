import Cocoa
import GriddleLib

/// Renders simulated windows with realistic macOS window chrome onto a desktop background.
class SimulatedDesktopView: NSView {
    var displaySystem: SimulatedDisplaySystem
    var screenInfo: ScreenInfo

    init(displaySystem: SimulatedDisplaySystem, screenInfo: ScreenInfo) {
        self.displaySystem = displaySystem
        self.screenInfo = screenInfo
        super.init(frame: NSRect(origin: .zero, size: screenInfo.frame.size))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let bounds = self.bounds

        // Desktop background — dark gradient
        let gradient = NSGradient(
            starting: NSColor(calibratedRed: 0.15, green: 0.12, blue: 0.25, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.20, alpha: 1.0)
        )
        gradient?.draw(in: bounds, angle: -90)

        drawMenuBar(in: bounds)

        // Draw each simulated window (AX coordinates: top-left origin → flip to AppKit bottom-left)
        // Unfocused windows first, focused window last (on top)
        for window in displaySystem.windows where !window.isFocused {
            drawWindow(window, in: bounds)
        }
        for window in displaySystem.windows where window.isFocused {
            drawWindow(window, in: bounds)
        }
    }

    // MARK: - Menu Bar

    /// The Apple menu and the focused app's menus on the left; Griddle, common status icons and the clock on the right.
    private func drawMenuBar(in bounds: NSRect) {
        let height: CGFloat = 25
        let bar = NSRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        NSColor(calibratedWhite: 0.15, alpha: 0.85).setFill()
        bar.fill()

        let appName = displaySystem.windows.first(where: \.isFocused)?.appName ?? "Finder"
        drawMenuBarImage(Self.symbol("apple.logo", size: 15), centredAt: 21, in: bar)
        var x: CGFloat = 40
        x += drawMenuBarText(appName, weight: .bold, at: x, in: bar) + 21
        for menu in Self.menus(for: appName) {
            x += drawMenuBarText(menu, at: x, in: bar) + 21
        }

        // A fixed time, so that the snapshots don't change
        let clock = "Thu 2 Apr  09:41"
        x = bar.maxX - 14 - Self.menuBarText(clock).size().width
        drawMenuBarText(clock, at: x, in: bar)
        let statusImages = [
            Self.symbol("switch.2", size: 13),
            Self.symbol("magnifyingglass", size: 13),
            Self.symbol("wifi", size: 13),
            Self.symbol("battery.100", size: 16),
            StatusBarController.menuBarIcon(),
        ]
        x -= 14
        for image in statusImages.compactMap({ $0 }) {
            drawMenuBarImage(image, centredAt: x - image.size.width / 2, in: bar)
            x -= image.size.width + 16
        }
    }

    private static func menus(for appName: String) -> [String] {
        switch appName {
        case "Safari": return ["File", "Edit", "View", "History", "Bookmarks", "Window", "Help"]
        case "Terminal": return ["Shell", "Edit", "View", "Window", "Help"]
        case "Notes": return ["File", "Edit", "Format", "View", "Window", "Help"]
        default: return ["File", "Edit", "View", "Go", "Window", "Help"]
        }
    }

    private static func symbol(_ name: String, size: CGFloat) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
    }

    private static func menuBarText(_ text: String, weight: NSFont.Weight = .regular) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: weight),
            .foregroundColor: NSColor.white,
        ])
    }

    /// Draws `text` vertically centred in the menu bar and returns its width.
    @discardableResult
    private func drawMenuBarText(_ text: String, weight: NSFont.Weight = .regular, at x: CGFloat, in bar: NSRect) -> CGFloat {
        let string = Self.menuBarText(text, weight: weight)
        let size = string.size()
        string.draw(at: NSPoint(x: x, y: (bar.midY - size.height / 2).rounded()))
        return size.width
    }

    /// Draws a template image in white, as the menu bar would.
    private func drawMenuBarImage(_ image: NSImage?, centredAt x: CGFloat, in bar: NSRect) {
        guard let image else { return }
        let white = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            NSColor.white.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let origin = NSPoint(x: (x - image.size.width / 2).rounded(), y: (bar.midY - image.size.height / 2).rounded(.down))
        white.draw(in: NSRect(origin: origin, size: image.size))
    }

    // MARK: - Windows

    private func drawWindow(_ window: SimWindow, in bounds: NSRect) {
        // Convert from AX/Quartz coords (top-left origin) to AppKit coords (bottom-left origin)
        let flippedY = bounds.height - window.frame.origin.y - window.frame.height
        let windowRect = NSRect(
            x: window.frame.origin.x,
            y: flippedY,
            width: window.frame.width,
            height: window.frame.height
        )

        let titleBarHeight: CGFloat = 28
        let cornerRadius: CGFloat = 10

        // Window shadow
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -4)
        shadow.shadowBlurRadius = 15
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)

        NSGraphicsContext.saveGraphicsState()
        shadow.set()

        // Window background (rounded rect)
        let windowPath = NSBezierPath(roundedRect: windowRect, xRadius: cornerRadius, yRadius: cornerRadius)
        NSColor(calibratedWhite: 0.18, alpha: 1.0).setFill()
        windowPath.fill()

        NSGraphicsContext.restoreGraphicsState()

        // Title bar
        let titleBarRect = NSRect(
            x: windowRect.origin.x,
            y: windowRect.origin.y + windowRect.height - titleBarHeight,
            width: windowRect.width,
            height: titleBarHeight
        )

        // Title bar background with top corners rounded
        let titleBarPath = NSBezierPath()
        titleBarPath.move(to: NSPoint(x: titleBarRect.minX, y: titleBarRect.minY))
        titleBarPath.line(to: NSPoint(x: titleBarRect.minX, y: titleBarRect.maxY - cornerRadius))
        titleBarPath.appendArc(
            withCenter: NSPoint(x: titleBarRect.minX + cornerRadius, y: titleBarRect.maxY - cornerRadius),
            radius: cornerRadius, startAngle: 180, endAngle: 90, clockwise: true
        )
        titleBarPath.line(to: NSPoint(x: titleBarRect.maxX - cornerRadius, y: titleBarRect.maxY))
        titleBarPath.appendArc(
            withCenter: NSPoint(x: titleBarRect.maxX - cornerRadius, y: titleBarRect.maxY - cornerRadius),
            radius: cornerRadius, startAngle: 90, endAngle: 0, clockwise: true
        )
        titleBarPath.line(to: NSPoint(x: titleBarRect.maxX, y: titleBarRect.minY))
        titleBarPath.close()

        // Focused windows have brighter title bars; unfocused are dimmer
        let titleBarBrightness: CGFloat = window.isFocused ? 0.25 : 0.18
        NSColor(calibratedWhite: titleBarBrightness, alpha: 1.0).setFill()
        titleBarPath.fill()

        // Title bar separator line
        NSColor(calibratedWhite: 0.15, alpha: 1.0).setFill()
        NSRect(x: titleBarRect.minX, y: titleBarRect.minY, width: titleBarRect.width, height: 1).fill()

        // Traffic lights — colored when focused, grey when unfocused
        let trafficLightY = titleBarRect.midY
        let trafficLightStartX = titleBarRect.minX + 14
        let lightRadius: CGFloat = 6

        let colors: [NSColor]
        if window.isFocused {
            colors = [
                NSColor(calibratedRed: 1.0, green: 0.38, blue: 0.34, alpha: 1.0),  // close (red)
                NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.24, alpha: 1.0),  // minimize (yellow)
                NSColor(calibratedRed: 0.30, green: 0.84, blue: 0.40, alpha: 1.0), // zoom (green)
            ]
        } else {
            let grey = NSColor(calibratedWhite: 0.35, alpha: 1.0)
            colors = [grey, grey, grey]
        }

        for (i, color) in colors.enumerated() {
            let cx = trafficLightStartX + CGFloat(i) * 20
            let lightRect = NSRect(x: cx - lightRadius, y: trafficLightY - lightRadius, width: lightRadius * 2, height: lightRadius * 2)
            color.setFill()
            NSBezierPath(ovalIn: lightRect).fill()
        }

        // Title text — brighter for focused window
        let titleAlpha: CGFloat = window.isFocused ? 0.9 : 0.5
        let titleFont = NSFont.systemFont(ofSize: 12, weight: .medium)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: NSColor.white.withAlphaComponent(titleAlpha)
        ]
        let titleSize = (window.title as NSString).size(withAttributes: titleAttrs)
        let titleX = titleBarRect.midX - titleSize.width / 2
        let titleY = titleBarRect.midY - titleSize.height / 2
        (window.title as NSString).draw(at: NSPoint(x: titleX, y: titleY), withAttributes: titleAttrs)

        // Content area — subtle color based on app name
        let contentRect = NSRect(
            x: windowRect.origin.x,
            y: windowRect.origin.y,
            width: windowRect.width,
            height: windowRect.height - titleBarHeight
        )

        let contentColor: NSColor
        switch window.appName.lowercased() {
        case "safari":
            contentColor = NSColor(calibratedRed: 0.14, green: 0.14, blue: 0.16, alpha: 1.0)
        case "terminal":
            contentColor = NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.07, alpha: 1.0)
        case "notes":
            contentColor = NSColor(calibratedRed: 0.20, green: 0.18, blue: 0.12, alpha: 1.0)
        case "finder":
            contentColor = NSColor(calibratedRed: 0.16, green: 0.16, blue: 0.18, alpha: 1.0)
        default:
            contentColor = NSColor(calibratedWhite: 0.18, alpha: 1.0)
        }

        // Bottom corners rounded
        let contentPath = NSBezierPath()
        contentPath.move(to: NSPoint(x: contentRect.minX, y: contentRect.maxY))
        contentPath.line(to: NSPoint(x: contentRect.minX, y: contentRect.minY + cornerRadius))
        contentPath.appendArc(
            withCenter: NSPoint(x: contentRect.minX + cornerRadius, y: contentRect.minY + cornerRadius),
            radius: cornerRadius, startAngle: 180, endAngle: 270
        )
        contentPath.line(to: NSPoint(x: contentRect.maxX - cornerRadius, y: contentRect.minY))
        contentPath.appendArc(
            withCenter: NSPoint(x: contentRect.maxX - cornerRadius, y: contentRect.minY + cornerRadius),
            radius: cornerRadius, startAngle: 270, endAngle: 360
        )
        contentPath.line(to: NSPoint(x: contentRect.maxX, y: contentRect.maxY))
        contentPath.close()

        contentColor.setFill()
        contentPath.fill()

        // App name label in content area
        let appFont = NSFont.systemFont(ofSize: 14, weight: .light)
        let appAttrs: [NSAttributedString.Key: Any] = [
            .font: appFont,
            .foregroundColor: NSColor.white.withAlphaComponent(0.3)
        ]
        let appSize = (window.appName as NSString).size(withAttributes: appAttrs)
        let appX = contentRect.midX - appSize.width / 2
        let appY = contentRect.midY - appSize.height / 2
        (window.appName as NSString).draw(at: NSPoint(x: appX, y: appY), withAttributes: appAttrs)
    }
}
