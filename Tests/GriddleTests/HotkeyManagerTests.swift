import Testing
import CoreGraphics
@testable import GriddleLib

/// Drives HotkeyManager's key handling directly, without registering Carbon hotkeys.
@Suite("HotkeyManager grid keys")
struct HotkeyManagerTests {
    private static let keyQ: UInt16 = 12
    private static let keyW: UInt16 = 13
    private static let keyE: UInt16 = 14
    private static let keyA: UInt16 = 0
    private static let keyS: UInt16 = 1
    private static let keyD: UInt16 = 2
    private static let keyZ: UInt16 = 6
    private static let keyEscape: UInt16 = 53

    private static let left = ScreenInfo(
        id: "left", localizedName: "Left",
        frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
        visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 800))
    private static let right = ScreenInfo(
        id: "right", localizedName: "Right",
        frame: CGRect(x: 1200, y: 0, width: 1200, height: 800),
        visibleFrame: CGRect(x: 1200, y: 0, width: 1200, height: 800))

    private func makeSystem(windowOn screen: ScreenInfo) -> SimulatedDisplaySystem {
        let window = SimWindow(
            title: "Test", appName: "Test",
            frame: CGRect(x: screen.frame.minX + 50, y: 50, width: 300, height: 200), isFocused: true)
        return SimulatedDisplaySystem(screens: [Self.left, Self.right], windows: [window])
    }

    /// 3×2 by default, with a 2×2 override on the right-hand screen.
    private func makeMixedConfig() -> GriddleConfig {
        var config = GriddleConfig.default
        config.activeLayoutID = "3x2"
        config.screenLayouts = ["right": "2x2"]
        return config
    }

    @Test("keys follow the 2x2 layout on its screen", arguments: [
        (HotkeyManagerTests.keyQ, CGRect(x: 1200, y: 0, width: 600, height: 400)),
        (HotkeyManagerTests.keyW, CGRect(x: 1800, y: 0, width: 600, height: 400)),
        (HotkeyManagerTests.keyA, CGRect(x: 1200, y: 400, width: 600, height: 400)),
        (HotkeyManagerTests.keyS, CGRect(x: 1800, y: 400, width: 600, height: 400)),
    ])
    func smallerLayoutOnSecondScreen(key: UInt16, expected: CGRect) {
        let system = makeSystem(windowOn: Self.right)
        let manager = HotkeyManager(config: makeMixedConfig(), displaySystem: system, inputSource: ScriptedInputSource())
        manager.handleGridKey(key)
        #expect(system.focusedWindow?.frame == expected)
    }

    @Test("keys outside the screen's layout do nothing", arguments: [HotkeyManagerTests.keyE, HotkeyManagerTests.keyD])
    func keyOutsideLayout(key: UInt16) {
        let system = makeSystem(windowOn: Self.right)
        let before = system.focusedWindow?.frame
        let manager = HotkeyManager(config: makeMixedConfig(), displaySystem: system, inputSource: ScriptedInputSource())
        manager.handleGridKey(key)
        #expect(system.focusedWindow?.frame == before)
    }

    @Test("the other screen keeps its 3x2 mapping")
    func largerLayoutOnFirstScreen() {
        let system = makeSystem(windowOn: Self.left)
        let manager = HotkeyManager(config: makeMixedConfig(), displaySystem: system, inputSource: ScriptedInputSource())
        manager.handleGridKey(Self.keyA)
        #expect(system.focusedWindow?.frame.origin == CGPoint(x: 0, y: 400))
    }

    @Test("hotkeys cover the keys of every layout in use")
    func hotKeyCodesAreUnion() {
        let system = makeSystem(windowOn: Self.left)
        let manager = HotkeyManager(config: makeMixedConfig(), displaySystem: system, inputSource: ScriptedInputSource())
        #expect(Set(manager.gridHotKeyCodes) == [Self.keyQ, Self.keyW, Self.keyE, Self.keyA, Self.keyS, Self.keyD])
    }

    @Test("a prefix abandoned in the HUD doesn't affect the next hotkey")
    func abandonedPrefix() {
        var config = GriddleConfig.default
        config.layouts.append(.uniform(id: "2x4", name: "2×4", columns: 2, rows: 4))
        config.activeLayoutID = "2x4"
        let system = makeSystem(windowOn: Self.left)
        let input = ScriptedInputSource()
        let hud = HUDController(config: config, displaySystem: system, inputSource: input, presenter: NullHUDPresenter())
        let manager = HotkeyManager(config: config, displaySystem: system, inputSource: input)
        manager.hudController = hud
        input.start(handler: hud)

        manager.handleGridKey(Self.keyZ)
        #expect(hud.isHUDVisible)
        input.sendKeyDown(keyCode: Self.keyEscape)
        #expect(!hud.isHUDVisible)

        manager.handleGridKey(Self.keyQ)
        #expect(system.focusedWindow?.frame == CGRect(x: 0, y: 0, width: 600, height: 200))
    }

    @Test("a prefix hotkey then a child key selects the prefixed cell")
    func prefixThenChild() {
        var config = GriddleConfig.default
        config.layouts.append(.uniform(id: "2x4", name: "2×4", columns: 2, rows: 4))
        config.activeLayoutID = "2x4"
        let system = makeSystem(windowOn: Self.left)
        let input = ScriptedInputSource()
        let hud = HUDController(config: config, displaySystem: system, inputSource: input, presenter: NullHUDPresenter())
        let manager = HotkeyManager(config: config, displaySystem: system, inputSource: input)
        manager.hudController = hud
        input.start(handler: hud)

        // Z·Q anchors the first cell of row 3; Return confirms it.
        manager.handleGridKey(Self.keyZ)
        input.sendKeyDown(keyCode: Self.keyQ)
        input.sendKeyDown(keyCode: 36)
        #expect(system.focusedWindow?.frame == CGRect(x: 0, y: 400, width: 600, height: 200))
        #expect(!hud.isHUDVisible)
    }
}
