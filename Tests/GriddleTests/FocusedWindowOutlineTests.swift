import CoreGraphics
import Testing
@testable import GriddleLib

@Suite("Focused window outline")
struct FocusedWindowOutlineTests {
    @Test("the overlay is given the window that will move, relative to its own corner")
    func passedToOverlay() {
        let screen = ScreenInfo(id: "right", localizedName: "Right",
                                frame: CGRect(x: 1512, y: -458, width: 3440, height: 1440),
                                visibleFrame: CGRect(x: 1512, y: -433, width: 3440, height: 1415))
        let system = SimulatedDisplaySystem(screens: [screen], windows: [
            SimWindow(title: "Other", appName: "A", frame: CGRect(x: 1600, y: 0, width: 300, height: 300)),
            SimWindow(title: "Focused", appName: "B", frame: CGRect(x: 1612, y: -333, width: 700, height: 500), isFocused: true),
        ])
        let presenter = RecordingHUDPresenter()
        let hud = HUDController(config: .default, displaySystem: system, inputSource: ScriptedInputSource(), presenter: presenter)
        hud.showHUD()
        #expect(presenter.focusedWindow == CGRect(x: 100, y: 100, width: 700, height: 500))

        hud.handleModifierTap()
        system.windows[1].isFocused = false
        hud.showHUD()
        #expect(presenter.focusedWindow == nil)
    }

    @MainActor
    @Test("the outline goes round the window, and stays on screen")
    func outline() {
        let view = HUDOverlayView(frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
        #expect(view.focusedWindowOutline() == nil)
        view.focusedWindowFrame = CGRect(x: 100, y: 50, width: 300, height: 200)
        #expect(view.focusedWindowOutline() == CGRect(x: 97.5, y: 547.5, width: 305, height: 205))
        view.focusedWindowFrame = view.bounds
        #expect(view.focusedWindowOutline() == CGRect(x: 2.5, y: 2.5, width: 995, height: 795))
        view.focusedWindowFrame = CGRect(x: 2000, y: 50, width: 300, height: 200)
        #expect(view.focusedWindowOutline() == nil)
    }
}
