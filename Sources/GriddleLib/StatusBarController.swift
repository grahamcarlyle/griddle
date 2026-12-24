import Cocoa
import SwiftUI

/// Manages the menu-bar status item and the popover/settings UI.
public class StatusBarController: NSObject, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var configStore: ConfigStore
    private var hotkeyManager: HotkeyManager
    private var displaySystem: DisplaySystem
    private var clickMonitor: Any?
    /// The app that was in front when the popover opened, to return focus to when it closes.
    private var previousApp: NSRunningApplication?
    /// When the popover last closed, in system uptime like event timestamps.
    private var closedAt: TimeInterval = 0

    public init(configStore: ConfigStore, hotkeyManager: HotkeyManager, displaySystem: DisplaySystem) {
        self.configStore = configStore
        self.hotkeyManager = hotkeyManager
        self.displaySystem = displaySystem
        super.init()
        setupStatusItem()
        setupPopover()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = Self.menuBarIcon()
            button.action = #selector(togglePopover)
            button.target = self
            button.sendAction(on: .leftMouseDown) // Open on press, like a menu
        }
    }

    /// A 3×3 grid on a slightly raised plate. The system "grid" symbol has no border, so it looks like a hash.
    ///
    /// Lines are 1 point and cells 4 points, on whole points, so that they come out even on non-Retina screens.
    public static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let plate = NSRect(x: 1, y: 1, width: 16, height: 16)
            NSColor.black.set()

            // The border and the raised side: the plate swept down and to the right, around the cells.
            NSGraphicsContext.saveGraphicsState()
            let aroundCells = NSBezierPath(rect: rect)
            aroundCells.append(NSBezierPath(roundedRect: plate.insetBy(dx: 1, dy: 1), xRadius: 2, yRadius: 2))
            aroundCells.windingRule = .evenOdd
            aroundCells.addClip()
            for offset in [0, 0.25, 0.5] {
                NSBezierPath(roundedRect: plate.offsetBy(dx: offset, dy: -offset), xRadius: 3, yRadius: 3).fill()
            }
            NSGraphicsContext.restoreGraphicsState()

            for line in [CGFloat(5), 10] {
                NSRect(x: plate.minX + line, y: plate.minY, width: 1, height: plate.height).fill()
                NSRect(x: plate.minX, y: plate.minY + line, width: plate.width, height: 1).fill()
            }
            return true
        }
        image.isTemplate = true // Drawn in the menu bar's own colour
        image.accessibilityDescription = "Griddle"
        return image
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false // Including resizing when a section is opened or closed
        popover.delegate = self
        let hostingController = NSHostingController(
            rootView: SettingsView(configStore: configStore, hotkeyManager: hotkeyManager, screens: displaySystem.screens)
        )
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentSize = NSSize(width: 340, height: 520)
        popover.contentViewController = hostingController
        // Do the first layout now, so that the first click doesn't have to wait for it.
        hostingController.view.layoutSubtreeIfNeeded()
    }

    @objc private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else if let event = NSApp.currentEvent, event.type == .leftMouseDown, closedAt >= event.timestamp {
            // This click on the icon has just closed the popover, so don't open it again.
            return
        } else if let button = statusItem.button {
            previousApp = NSWorkspace.shared.frontmostApplication
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            // Take focus, for keyboard navigation and so that controls show their accent colour.
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                // Focus goes to whatever was clicked, so don't return it to the previous app.
                self?.previousApp = nil
                self?.closePopover()
            }
        }
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    /// Called however the popover was closed, including with Escape.
    public func popoverDidClose(_ notification: Notification) {
        closedAt = ProcessInfo.processInfo.systemUptime
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
        if NSApp.isActive, let previousApp, previousApp != .current {
            previousApp.activate(options: [])
        }
        previousApp = nil
    }
}
