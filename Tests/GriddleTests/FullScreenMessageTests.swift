import Foundation
import Testing
@testable import GriddleLib

/// Records what is on screen, so tests can tell the message and the grid apart.
private final class RecordingPresenter: HUDPresenter {
    enum Showing: Equatable { case nothing, grid, message(screenID: String) }
    private(set) var showing: Showing = .nothing

    func showOverlay(on screen: ScreenInfo, layout: GridLayout, keyLabels: [String], theme: HUDTheme) {
        // The real presenter would leave an earlier panel on screen.
        #expect(showing == .nothing)
        showing = .grid
    }
    func showDisabledOverlay(on screen: ScreenInfo, message: String, theme: HUDTheme) {
        #expect(showing == .nothing)
        showing = .message(screenID: screen.id)
    }
    func dismiss() { showing = .nothing }
    func updateHighlight(_ region: HighlightRegion?) {}
    func updateResizePreview(_ preview: ResizePreview?) {}
    func updateLayout(_ layout: GridLayout) {}
    func showWeightStatus() {}
    func updateFocusedWindow(_ frame: CGRect?) {}
    func updateOccupiedCells(_ cells: Set<Int>) {}
    func enterPrefixMode(reachableCells: [Int: String]) {}
    func exitPrefixMode() {}
    func showLayoutNameBanner(_ name: String) {}
}

@Suite("Full-screen message")
@MainActor
struct FullScreenMessageTests {
    private let laptop = ScreenInfo(id: "laptop", localizedName: "Laptop",
                                    frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                    visibleFrame: CGRect(x: 0, y: 34, width: 1512, height: 948))
    private let external = ScreenInfo(id: "external", localizedName: "External",
                                      frame: CGRect(x: 1512, y: 0, width: 3440, height: 1440),
                                      visibleFrame: CGRect(x: 1512, y: 31, width: 3440, height: 1409))
    private let presenter = RecordingPresenter()
    private let escapeKey: UInt16 = 53

    private func makeController(on screen: ScreenInfo? = nil) -> (HUDController, SimulatedDisplaySystem) {
        let sim = SimulatedDisplaySystem(screens: [laptop, external], windows: [
            SimWindow(title: "Video", appName: "Safari", frame: (screen ?? laptop).frame,
                      isFocused: true, isFullScreen: true)
        ])
        let controller = HUDController(config: .default, displaySystem: sim,
                                       inputSource: ScriptedInputSource(), presenter: presenter)
        return (controller, sim)
    }

    @Test("keys reach the app while the message is showing", arguments: [123, 124, 125, 126, 36, 12] as [UInt16])
    func keysPassThrough(keyCode: UInt16) {
        let (controller, _) = makeController()
        controller.handleModifierTap()
        #expect(presenter.showing == .message(screenID: "laptop"))
        #expect(controller.handleKeyDown(keyCode: keyCode, shiftHeld: false) == false)
        #expect(presenter.showing == .message(screenID: "laptop"))
    }

    @Test("Escape or another tap closes the message")
    func closing() {
        let (controller, _) = makeController()
        controller.handleModifierTap()
        #expect(controller.handleKeyDown(keyCode: escapeKey, shiftHeld: false))
        #expect(presenter.showing == .nothing)
        #expect(controller.handleKeyDown(keyCode: escapeKey, shiftHeld: false) == false)

        controller.handleModifierTap()
        controller.handleModifierTap()
        #expect(presenter.showing == .nothing)
    }

    @Test("the message closes by itself")
    func closesByItself() async throws {
        let (controller, _) = makeController()
        controller.handleModifierTap()
        try await Task.sleep(nanoseconds: 1_800_000_000)
        #expect(presenter.showing == .nothing)
    }

    @Test("the message's timer doesn't close an overlay opened after it")
    func timerLeavesOverlayOpen() async throws {
        let (controller, sim) = makeController()
        controller.handleModifierTap()
        controller.handleModifierTap() // close the message early
        sim.windows[0].isFullScreen = false
        controller.handleModifierTap()
        #expect(presenter.showing == .grid)
        try await Task.sleep(nanoseconds: 1_800_000_000)
        #expect(presenter.showing == .grid)
        #expect(controller.isHUDVisible)
    }

    @Test("a tap after leaving full screen replaces the message with the overlay")
    func overlayReplacesMessage() {
        let (controller, sim) = makeController()
        controller.handleModifierTap()
        sim.windows[0].isFullScreen = false
        controller.handleModifierTap()
        #expect(presenter.showing == .grid)
    }

    @Test("the message shows on the full-screen window's display")
    func messageScreen() {
        let (controller, _) = makeController(on: external)
        controller.handleModifierTap()
        #expect(presenter.showing == .message(screenID: "external"))
    }
}
