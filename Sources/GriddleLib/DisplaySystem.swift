import Foundation

/// Information about a display screen, decoupled from NSScreen.
///
/// Frames use AX/Quartz coordinates (origin at the primary screen's top left, y down), the same
/// as window positions. Convert with `flippedVertically` before passing them to AppKit.
public struct ScreenInfo: Identifiable, Hashable {
    public let id: String           // stable key for per-screen config (replaces screenKey)
    public let localizedName: String
    public let frame: CGRect
    public let visibleFrame: CGRect // excludes the menu bar and Dock

    public init(id: String, localizedName: String, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.localizedName = localizedName
        self.frame = frame
        self.visibleFrame = visibleFrame
    }

    /// Creates a ScreenInfo from NSScreen's AppKit frames (bottom-left origin).
    init(localizedName: String, appKitFrame: CGRect, appKitVisibleFrame: CGRect, primaryScreenHeight: CGFloat) {
        self.init(
            // Built from the AppKit origin: this is a key in saved configs, so it can't change.
            id: "\(localizedName) @ \(Int(appKitFrame.origin.x)),\(Int(appKitFrame.origin.y))",
            localizedName: localizedName,
            frame: appKitFrame.flippedVertically(primaryScreenHeight: primaryScreenHeight),
            visibleFrame: appKitVisibleFrame.flippedVertically(primaryScreenHeight: primaryScreenHeight)
        )
    }
}

extension CGRect {
    /// Converts between AppKit (bottom-left origin) and AX/Quartz (top-left origin) coordinates.
    /// Both are relative to the primary screen, so the same conversion works in either direction.
    func flippedVertically(primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: minX, y: primaryScreenHeight - maxY, width: width, height: height)
    }
}

extension Sequence where Element == ScreenInfo {
    /// The screen containing `point`, given in AX/Quartz coordinates.
    func containing(_ point: CGPoint) -> ScreenInfo? {
        first { $0.frame.contains(point) }
    }
}

/// Abstracts all display and window system interactions.
/// Real implementation uses AX APIs + NSScreen; simulated implementation uses a model.
public protocol DisplaySystem: AnyObject {
    // Screen enumeration
    var screens: [ScreenInfo] { get }
    var mainScreen: ScreenInfo? { get }

    // Focused window
    func screenForFocusedWindow() -> ScreenInfo?
    func isFocusedWindowFullScreen() -> Bool
    func focusedWindowFrame() -> CGRect?

    /// Where the focused window and the other windows on screen are.
    func windowArrangement() -> WindowArrangement

    // Window movement — takes pre-computed frame
    func moveFocusedWindow(to frame: CGRect)
}

/// Delivers input events (modifier taps, key presses) to a handler.
public protocol InputSource {
    func start(handler: InputHandler)
    func stop()
    /// Cancel a pending modifier tap (e.g. when a hotkey fires before modifier release).
    func cancelModifierTap()
}

/// Receives input events from an InputSource.
public protocol InputHandler: AnyObject {
    func handleModifierTap()
    @discardableResult
    func handleKeyDown(keyCode: UInt16, shiftHeld: Bool) -> Bool
    func handleShiftFlagsChanged(held: Bool)
}

extension InputHandler {
    public func handleShiftFlagsChanged(held: Bool) {}
}
