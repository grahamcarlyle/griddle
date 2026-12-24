import Cocoa
import ApplicationServices

/// Real implementation of DisplaySystem using Accessibility APIs and NSScreen.
public class RealDisplaySystem: DisplaySystem {

    public init() {}

    // MARK: - Screen enumeration

    public var screens: [ScreenInfo] {
        NSScreen.screens.map { screenInfo(from: $0) }
    }

    public var mainScreen: ScreenInfo? {
        NSScreen.main.map { screenInfo(from: $0) }
    }

    /// Height of the primary screen, which both AppKit and AX/Quartz coordinates are relative to.
    static var primaryScreenHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    // MARK: - Focused window

    public func screenForFocusedWindow() -> ScreenInfo? {
        guard let window = focusedWindow(), let pos = position(of: window) else { return nil }
        let screens = self.screens
        return screens.containing(pos) ?? mainScreen ?? screens.first
    }

    public func isFocusedWindowFullScreen() -> Bool {
        guard let window = focusedWindow() else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value) == .success,
              let isFullScreen = value as? Bool else {
            return false
        }
        return isFullScreen
    }

    public func focusedWindowFrame() -> CGRect? {
        focusedWindow().flatMap { frame(of: $0) }
    }

    public func windowArrangement() -> WindowArrangement {
        // Positions and owners are available without Screen Recording permission; only titles need it.
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return WindowArrangement()
        }
        var windows = Self.appWindows(in: list, excluding: ProcessInfo.processInfo.processIdentifier)

        var focusedFrame: CGRect?
        if let focused = focusedWindow() {
            var pid: pid_t = 0
            AXUIElementGetPid(focused, &pid)
            if let index = Self.indexOfFocusedWindow(in: windows, pid: pid, position: position(of: focused)) {
                focusedFrame = windows.remove(at: index).frame
            }
            focusedFrame = frame(of: focused) ?? focusedFrame
        }
        return WindowArrangement(focused: focusedFrame, others: windows.map(\.frame))
    }

    struct AppWindow: Equatable {
        var pid: pid_t
        var frame: CGRect
    }

    /// Picks ordinary, visible app windows out of a window server list, keeping its front-to-back order.
    static func appWindows(in list: [[String: Any]], excluding ownPID: pid_t) -> [AppWindow] {
        list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0, // Leaves out the menu bar, Dock and floating panels
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= 100, frame.height >= 100 // Leaves out helper windows
            else { return nil }
            return AppWindow(pid: pid, frame: frame)
        }
    }

    /// Finds the focused window by position, as Accessibility doesn't give its window server ID.
    static func indexOfFocusedWindow(in windows: [AppWindow], pid: pid_t, position: CGPoint?) -> Int? {
        let atPosition = position.flatMap { position in
            windows.firstIndex {
                $0.pid == pid && abs($0.frame.minX - position.x) <= 2 && abs($0.frame.minY - position.y) <= 2
            }
        }
        return atPosition ?? windows.firstIndex { $0.pid == pid }
    }

    // MARK: - Window movement

    public func moveFocusedWindow(to frame: CGRect) {
        guard let window = focusedWindow() else { return }
        setFrame(frame, for: window)
    }

    // MARK: - Private helpers

    private func focusedWindow() -> AXUIElement? {
        // Griddle is in front while its settings popover is open; that isn't a window to tile.
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var focusedWindow: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindow) == .success else {
            return nil
        }
        return (focusedWindow as! AXUIElement)
    }

    private func position(of window: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &value) == .success,
              let value else { return nil }
        var position = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &position)
        return position
    }

    private func frame(of window: AXUIElement) -> CGRect? {
        var value: CFTypeRef?
        guard let position = position(of: window),
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &value) == .success,
              let value else { return nil }
        var size = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }

    private func applicationElement(for window: AXUIElement) -> AXUIElement? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success else { return nil }
        return AXUIElementCreateApplication(pid)
    }

    private func setFrame(_ frame: CGRect, for window: AXUIElement) {
        var pos = frame.origin
        var size = frame.size

        // Some apps (JetBrains IDEs, Electron apps) enable AXEnhancedUserInterface
        // which causes AX attribute sets to behave erratically. Temporarily disable it.
        let appElement = applicationElement(for: window)
        var enhancedUI = false
        if let appElement = appElement {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, &value) == .success,
               let boolValue = value as? Bool, boolValue {
                enhancedUI = true
                AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, false as CFBoolean)
            }
        }

        // Size, position, size: the standard pattern used by Rectangle, Loop, and Yabai.
        if let sizeValue = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }
        if let posValue = AXValueCreate(.cgPoint, &pos) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
        }
        if let sizeValue = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }

        if enhancedUI, let appElement = appElement {
            AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, true as CFBoolean)
        }
    }

    // MARK: - NSScreen → ScreenInfo conversion

    private func screenInfo(from screen: NSScreen) -> ScreenInfo {
        ScreenInfo(
            localizedName: screen.localizedName,
            appKitFrame: screen.frame,
            appKitVisibleFrame: screen.visibleFrame,
            primaryScreenHeight: Self.primaryScreenHeight
        )
    }
}
