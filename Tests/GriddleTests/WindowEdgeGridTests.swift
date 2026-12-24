import CoreGraphics
import Foundation
import Testing
@testable import GriddleLib

@Suite("Window edge grid")
struct WindowEdgeGridTests {
    let area = CGRect(x: 0, y: 25, width: 1920, height: 1055)

    /// Column and row lines in points, including the edges of the area. Leaves out splitting unless asked.
    private func lines(_ windows: [CGRect], focused: CGRect? = nil, area: CGRect? = nil, atLeast: (columns: Int, rows: Int) = (1, 1)) -> (x: [Int], y: [Int]) {
        let area = area ?? self.area
        let base = GridLayout.uniform(id: "edges", name: "Edges", columns: atLeast.columns, rows: atLeast.rows)
        let layout = WindowEdgeGrid.layout(from: base, windows: WindowArrangement(focused: focused, others: windows), area: area)
        return (layout.columnOffsets().map { Int((area.minX + $0 * area.width).rounded()) },
                layout.rowOffsets().map { Int((area.minY + $0 * area.height).rounded()) })
    }

    @Test("lines follow the edges of other windows")
    func followsEdges() {
        let result = lines([CGRect(x: 0, y: 25, width: 760, height: 1055), CGRect(x: 760, y: 25, width: 560, height: 640)])
        #expect(result.x == [0, 760, 1320, 1920])
        #expect(result.y == [25, 665, 1080])
    }

    @Test("big cells are split evenly until there are three columns and rows")
    func splits() {
        func split(_ windows: [CGRect], focused: CGRect? = nil, area: CGRect? = nil) -> (x: [Int], y: [Int]) {
            lines(windows, focused: focused, area: area, atLeast: (3, 3))
        }
        // No windows: an even 3×3
        #expect(split([]).x == [0, 640, 1280, 1920])
        #expect(split([]).y == [25, 377, 728, 1080])
        // One window: its edge stays, and the bigger side is halved
        let one = split([], focused: CGRect(x: 0, y: 25, width: 1200, height: 1055))
        #expect(one.x == [0, 600, 1200, 1920])
        #expect(one.y == [25, 377, 728, 1080])
        #expect(split([CGRect(x: 0, y: 25, width: 500, height: 1055)]).x == [0, 500, 1210, 1920])
        // Three or more from the windows: left alone
        let columns = [CGRect(x: 0, y: 25, width: 300, height: 1055), CGRect(x: 300, y: 25, width: 400, height: 1055),
                       CGRect(x: 700, y: 25, width: 500, height: 1055)]
        #expect(split(columns).x == [0, 300, 700, 1200, 1920])
        #expect(split(Array(columns.prefix(2))).x == [0, 300, 700, 1920])
        // More, if that's what is set
        let more = lines([], focused: CGRect(x: 0, y: 25, width: 1200, height: 1055), atLeast: (6, 4))
        #expect(more.x == [0, 300, 600, 900, 1200, 1560, 1920])
        #expect(more.y.count == 5)
        // Never into cells that are too small
        #expect(split([], area: CGRect(x: 0, y: 0, width: 400, height: 300)).x == [0, 200, 400])
    }

    @Test("with no windows, there are no lines")
    func noWindows() {
        #expect(lines([]).x == [0, 1920])
        #expect(lines([]).y == [25, 1080])
    }

    @Test("windows hidden behind others are ignored, partly visible edges aren't")
    func hiddenWindows() {
        let front = CGRect(x: 0, y: 25, width: 1000, height: 1055)
        #expect(lines([front, CGRect(x: 200, y: 200, width: 400, height: 400)]).x == [0, 1000, 1920])
        // In front, the same window's edges count
        #expect(lines([CGRect(x: 200, y: 200, width: 400, height: 400), front]).x == [0, 200, 600, 1000, 1920])
        // Left edge is covered, right edge isn't
        #expect(lines([front, CGRect(x: 500, y: 25, width: 900, height: 1055)]).x == [0, 1000, 1400, 1920])
    }

    @Test("windows hidden behind the focused window are ignored")
    func hiddenBehindFocused() {
        // As found on a real screen: a small prompt behind the only window in view
        let screen = CGRect(x: 1512, y: 0, width: 3440, height: 1440)
        let focused = CGRect(x: 1512, y: 31, width: 2293, height: 1409)
        let prompt = CGRect(x: 3001, y: 338, width: 461, height: 181)
        let result = lines([prompt], focused: focused, area: screen)
        #expect(result.x == [1512, 3805, 4952])
        #expect(result.y == [0, 1440])
        // Moved into view, it counts
        #expect(lines([prompt.offsetBy(dx: 1000, dy: 0)], focused: focused, area: screen).x == [1512, 4001, 4462, 4952])
    }

    @Test("the focused window only counts when no others can be seen on its screen")
    func focusedWindow() {
        let focused = CGRect(x: 0, y: 25, width: 1200, height: 1055)
        #expect(lines([], focused: focused).x == [0, 1200, 1920])
        #expect(lines([CGRect(x: 1200, y: 25, width: 400, height: 1055)], focused: focused).x == [0, 1200, 1600, 1920])
        #expect(lines([CGRect(x: 0, y: 25, width: 700, height: 1055)], focused: focused.offsetBy(dx: 300, dy: 0)).x == [0, 700, 1920])
        #expect(lines([CGRect(x: 5000, y: 25, width: 700, height: 700)], focused: focused).x == [0, 1200, 1920])
    }

    @Test("nearly aligned edges and edges near the screen's edge don't make thin strips")
    func noThinStrips() {
        let result = lines([CGRect(x: 8, y: 33, width: 944, height: 1039), CGRect(x: 960, y: 33, width: 952, height: 500)])
        #expect(result.x.count == 3)
        #expect([952, 960].contains(result.x[1]))
        #expect(result.y == [25, 533, 1080])
    }

    @Test("an edge shared by several windows beats a longer one next to it")
    func sharedEdgesWin() {
        let result = lines([
            CGRect(x: 0, y: 25, width: 900, height: 400), CGRect(x: 0, y: 625, width: 900, height: 455),
            CGRect(x: 1000, y: 200, width: 920, height: 600),
        ])
        #expect(result.x == [0, 900, 1920])
    }

    @Test("many windows stay within the biggest grid")
    func manyWindows() {
        let windows = (0..<30).map { CGRect(x: 20 + $0 * 60, y: 40 + $0 * 30, width: 300, height: 200) }
        let layout = WindowEdgeGrid.layout(from: .windowEdges, windows: WindowArrangement(others: windows), area: area)
        #expect(layout.columns <= WindowEdgeGrid.maxColumns && layout.columns > 1)
        #expect(layout.rows <= WindowEdgeGrid.maxRows && layout.rows > 1)
        #expect(layout.cells.count == layout.columns * layout.rows)
        let map = KeyMap.build(for: .spatial, columns: layout.columns, rows: layout.rows)
        #expect(map.bindings.values.allSatisfy { if case .direct = $0 { return true } else { return false } })
    }

    @Test("only windows on the screen count, including one to the left of the main screen")
    func otherScreens() {
        let left = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let windows = [CGRect(x: -1440, y: 100, width: 700, height: 900), CGRect(x: 0, y: 25, width: 800, height: 1055)]
        #expect(lines(windows, area: left).x == [-1440, -740, 0])
        #expect(lines(windows).x == [0, 800, 1920])
    }

    @Test("cells mostly covered by a window are occupied")
    func occupied() {
        let system = SimulatedDisplaySystem()
        let windows = WindowArrangement(others: [
            CGRect(x: 0, y: 25, width: 760, height: 1055), CGRect(x: 760, y: 25, width: 560, height: 640),
        ])
        let layout = WindowEdgeGrid.layout(from: .windowEdges, windows: windows, area: area)
        #expect(WindowEdgeGrid.occupiedCells(in: layout, windows: windows, on: system.mainScreen!) == [0, 1, 3, 4, 6])
    }
}

@Suite("Window Edges layout")
struct WindowEdgesLayoutTests {
    let q: UInt16 = 12, w: UInt16 = 13, e: UInt16 = 14, r: UInt16 = 15, c: UInt16 = 8, right: UInt16 = 124

    private func makeSystem() -> SimulatedDisplaySystem {
        let system = SimulatedDisplaySystem()
        system.windows = [
            SimWindow(title: "A", appName: "A", frame: CGRect(x: 0, y: 25, width: 760, height: 1055)),
            SimWindow(title: "B", appName: "B", frame: CGRect(x: 760, y: 25, width: 560, height: 640)),
            SimWindow(title: "Focused", appName: "C", frame: CGRect(x: 640, y: 220, width: 700, height: 500), isFocused: true),
        ]
        return system
    }

    private var config: GriddleConfig {
        var config = GriddleConfig.default
        config.activeLayoutID = GridLayout.windowEdges.id
        return config
    }

    private func isClose(_ a: CGRect?, _ b: CGRect) -> Bool {
        guard let a else { return false }
        return abs(a.minX - b.minX) < 0.01 && abs(a.minY - b.minY) < 0.01
            && abs(a.width - b.width) < 0.01 && abs(a.height - b.height) < 0.01
    }

    @Test("two keys in the overlay fill the gap beside the other windows")
    func fillsGap() {
        let system = makeSystem()
        let hud = HUDController(config: config, displaySystem: system, inputSource: ScriptedInputSource(), presenter: NullHUDPresenter())
        hud.showHUD()
        hud.handleKeyDown(keyCode: e, shiftHeld: false)
        hud.handleKeyDown(keyCode: c, shiftHeld: false)
        #expect(isClose(system.focusedWindow?.frame, CGRect(x: 1320, y: 25, width: 600, height: 1055)))
        #expect(!hud.isHUDVisible)
    }

    @Test("a hotkey uses the windows as they are when it's pressed")
    func hotkey() {
        let system = makeSystem()
        let manager = HotkeyManager(config: config, displaySystem: system, inputSource: ScriptedInputSource())
        #expect(manager.gridHotKeyCodes.count == 18)
        manager.handleGridKey(e)
        #expect(isClose(system.focusedWindow?.frame, CGRect(x: 1320, y: 25, width: 600, height: 320)))

        system.windows.remove(at: 1)
        let expected = CGRect(x: 760, y: 25, width: 580, height: 1055.0 / 3)
        manager.handleGridKey(w)
        #expect(isClose(system.focusedWindow?.frame, expected))
        manager.handleGridKey(r) // No such cell
        #expect(isClose(system.focusedWindow?.frame, expected))
    }

    @Test("a fourth row is reached with two key presses, and every key it could need is a hotkey")
    func fourRows() {
        for style in KeyStyle.allCases {
            let store = ConfigStore(config: config)
            store.config.keyStyle = style
            store.setSmallestGrid(layoutID: GridLayout.windowEdges.id, columns: 6, rows: 4)
            let system = SimulatedDisplaySystem()
            let layout = store.activeLayout!.resolved(on: system.mainScreen!, using: system)
            #expect(layout.columns == 6 && layout.rows == 4)
            let map = KeyMap.build(for: style, columns: layout.columns, rows: layout.rows)
            #expect(map.labels.count == 24)
            let manager = HotkeyManager(config: store.config, displaySystem: system, inputSource: ScriptedInputSource())
            #expect(Set(map.topLevelKeyCodes).isSubset(of: manager.gridHotKeyCodes))
        }
    }

    @Test("the smallest grid is saved, and only for this kind of layout")
    func smallestGridSaved() throws {
        let store = ConfigStore(config: .default)
        store.renameLayout(id: GridLayout.windowEdges.id, name: "Mine")
        store.setSmallestGrid(layoutID: GridLayout.windowEdges.id, columns: 5, rows: 2)
        store.setSmallestGrid(layoutID: "2x2", columns: 5, rows: 2)
        let saved = try JSONDecoder().decode(GriddleConfig.self, from: JSONEncoder().encode(store.config))
        let dynamic = saved.layouts.first { $0.isDynamic }
        let layout = try #require(dynamic)
        #expect(layout.columns == 5 && layout.rows == 2 && layout.cells.count == 10 && layout.name == "Mine")
        #expect(saved.layouts.first { $0.id == "2x2" }?.columns == 2)
    }

    @Test("resizing with Shift+arrow applies to the move but isn't saved")
    func resizeNotSaved() {
        let system = makeSystem()
        let hud = HUDController(config: config, displaySystem: system, inputSource: ScriptedInputSource(), presenter: NullHUDPresenter())
        var saved = false
        hud.onLayoutEdited = { _ in saved = true }
        hud.showHUD()
        hud.handleKeyDown(keyCode: right, shiftHeld: true)
        hud.handleKeyDown(keyCode: q, shiftHeld: false)
        hud.handleKeyDown(keyCode: q, shiftHeld: false)
        #expect((system.focusedWindow?.frame.width ?? 0) > 770)
        #expect(!saved)
    }

    @Test("is added once to an existing config, and stays removed")
    func addedOnce() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("griddle-\(UUID().uuidString)/config.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"""
        {"activeLayoutID":"mine","modifier":{"keys":["ctrl"]},"layouts":[{"id":"mine","name":"Mine","columns":1,"rows":1,"cells":[{"col":0,"row":0,"colSpan":1,"rowSpan":1}]}]}
        """#.utf8).write(to: url)

        let store = ConfigStore(configURL: url)
        #expect(store.config.layouts.map(\.id) == ["mine", "window-edges"])
        #expect(store.config.activeLayoutID == "mine")
        store.removeLayout(id: "window-edges")
        #expect(ConfigStore(configURL: url).config.layouts.map(\.id) == ["mine"])
        store.addLayout(.windowEdges)
        #expect(ConfigStore(configURL: url).config.layouts.last?.isDynamic == true)
    }

    @Test("the window list leaves out panels, helper windows and Griddle")
    func windowList() {
        func info(pid: Int32, layer: Int = 0, alpha: Double = 1, _ frame: CGRect) -> [String: Any] {
            ["kCGWindowOwnerPID": pid, "kCGWindowLayer": layer, "kCGWindowAlpha": alpha,
             "kCGWindowBounds": frame.dictionaryRepresentation]
        }
        let frame = CGRect(x: 10, y: 40, width: 500, height: 400)
        let list = [
            info(pid: 1, frame), info(pid: 2, layer: 25, frame), info(pid: 3, alpha: 0, frame),
            info(pid: 4, CGRect(x: 0, y: 0, width: 30, height: 30)), info(pid: 99, frame),
            info(pid: 1, frame.offsetBy(dx: 100, dy: 0)),
        ]
        let windows = RealDisplaySystem.appWindows(in: list, excluding: 99)
        #expect(windows.map(\.pid) == [1, 1])
        #expect(windows.map(\.frame.minX) == [10, 110])
        #expect(RealDisplaySystem.indexOfFocusedWindow(in: windows, pid: 1, position: CGPoint(x: 111, y: 40)) == 1)
        #expect(RealDisplaySystem.indexOfFocusedWindow(in: windows, pid: 1, position: nil) == 0)
        #expect(RealDisplaySystem.indexOfFocusedWindow(in: windows, pid: 5, position: nil) == nil)
    }
}
