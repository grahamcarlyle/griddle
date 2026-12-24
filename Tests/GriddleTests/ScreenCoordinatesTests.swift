import CoreGraphics
import Testing
@testable import GriddleLib

/// AppKit frames have a bottom-left origin; ScreenInfo and window positions have a top-left one.
@Suite("Screen coordinates")
struct ScreenCoordinatesTests {
    private static let primaryHeight: CGFloat = 982

    private static func screen(_ name: String, frame: CGRect, visibleFrame: CGRect? = nil) -> ScreenInfo {
        ScreenInfo(localizedName: name, appKitFrame: frame, appKitVisibleFrame: visibleFrame ?? frame,
                   primaryScreenHeight: primaryHeight)
    }

    private static let laptop = screen("Laptop", frame: CGRect(x: 0, y: 0, width: 1512, height: 982))

    @Test("menu bar and Dock insets are at the right ends, and the overlay covers the visible area")
    func visibleDock() {
        // 34pt menu bar at the top, 80pt Dock at the bottom
        let appKitVisible = CGRect(x: 0, y: 80, width: 1512, height: 868)
        let info = Self.screen("Laptop", frame: Self.laptop.frame, visibleFrame: appKitVisible)

        #expect(info.visibleFrame == CGRect(x: 0, y: 34, width: 1512, height: 868))
        #expect(info.visibleFrame.flippedVertically(primaryScreenHeight: Self.primaryHeight) == appKitVisible)
    }

    @Test("a taller screen beside the primary one is found for windows anywhere on it")
    func sideBySide() {
        let external = Self.screen("External", frame: CGRect(x: 1512, y: -458, width: 3440, height: 1440))
        let screens = [Self.laptop, external]

        #expect(external.frame == CGRect(x: 1512, y: 0, width: 3440, height: 1440))
        #expect(screens.containing(CGPoint(x: 1600, y: 10)) == external)
        #expect(screens.containing(CGPoint(x: 1600, y: 1400)) == external)
        #expect(screens.containing(CGPoint(x: 100, y: 500)) == Self.laptop)
    }

    @Test("vertically stacked screens aren't mixed up")
    func stacked() {
        let above = Self.screen("Above", frame: CGRect(x: 0, y: 982, width: 1920, height: 1080))
        let below = Self.screen("Below", frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080))
        let screens = [Self.laptop, above, below]

        #expect(screens.containing(CGPoint(x: 100, y: -1000)) == above)
        #expect(screens.containing(CGPoint(x: 100, y: 100)) == Self.laptop)
        #expect(screens.containing(CGPoint(x: 100, y: 1000)) == below)
    }

    @Test("screen IDs keep the AppKit origin, so saved per-screen layouts still match")
    func stableID() {
        let external = Self.screen("DELL U3415W", frame: CGRect(x: 1512, y: -458, width: 3440, height: 1440))
        #expect(external.id == "DELL U3415W @ 1512,-458")
    }
}
