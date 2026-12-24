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
            button.image = NSImage(systemSymbolName: "grid", accessibilityDescription: "Griddle")
            button.action = #selector(togglePopover)
            button.target = self
            button.sendAction(on: .leftMouseDown) // Open on press, like a menu
        }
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
