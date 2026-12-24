import Cocoa
import Carbon


/// Maps keyboard shortcuts to grid cells and registers global hotkeys.
public class HotkeyManager {
    private var config: GriddleConfig
    private let displaySystem: DisplaySystem
    private var inputSource: InputSource
    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var hotKeyIDToKeyCode: [UInt32: UInt16] = [:]  // hotKeyID -> keyCode
    /// Key maps by layout ID, for every layout that could be active on a screen.
    private var keyMaps: [String: KeyMap]
    private var nextID: UInt32 = 1
    private var cycleHotKeyRef: EventHotKeyRef?
    private var cycleHotKeyID: UInt32 = 0
    private var cycleReverseHotKeyRef: EventHotKeyRef?
    private var cycleReverseHotKeyID: UInt32 = 0
    public weak var hudController: HUDController?
    public var onLayoutCycle: ((_ reverse: Bool) -> Void)?

    public init(config: GriddleConfig, displaySystem: DisplaySystem, inputSource: InputSource) {
        self.config = config
        self.displaySystem = displaySystem
        self.inputSource = inputSource
        self.keyMaps = Self.buildKeyMaps(for: config)
    }

    public func update(config: GriddleConfig) {
        self.config = config
        unregisterAll()
        keyMaps = Self.buildKeyMaps(for: config)
        register()
    }

    /// The same key can mean a different cell in each layout, so each layout needs its own map.
    private static func buildKeyMaps(for config: GriddleConfig) -> [String: KeyMap] {
        var maps: [String: KeyMap] = [:]
        for layout in config.layoutsInUse() where maps[layout.id] == nil {
            maps[layout.id] = KeyMap.build(for: config.keyStyle, columns: layout.columns, rows: layout.rows)
        }
        return maps
    }

    /// Key codes needing a hotkey: all direct and prefix keys used by any layout in use.
    var gridHotKeyCodes: [UInt16] {
        var codes = Set(keyMaps.values.flatMap(\.topLevelKeyCodes))
        if config.layoutsInUse().contains(where: \.isDynamic) {
            // The grid isn't known until a key is pressed. With three rows, every key gets used.
            codes.formUnion(KeyMap.build(for: config.keyStyle, columns: WindowEdgeGrid.maxColumns, rows: 3).topLevelKeyCodes)
        }
        return codes.sorted()
    }

    public func register() {
        // Install event handler once
        if eventHandlerRef == nil {
            var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                         eventKind: OSType(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(),
                                { (_, event, userData) -> OSStatus in
                                    guard let ud = userData else { return noErr }
                                    let mgr = Unmanaged<HotkeyManager>.fromOpaque(ud).takeUnretainedValue()
                                    return mgr.handleHotKey(event: event)
                                },
                                1, &eventSpec,
                                Unmanaged.passUnretained(self).toOpaque(),
                                &eventHandlerRef)
        }

        let modifiers = carbonModifiers(from: config.modifier.keys)

        for keyCode in gridHotKeyCodes {
            let id = nextID
            nextID += 1
            hotKeyIDToKeyCode[id] = keyCode
            let hotKeyID = EventHotKeyID(signature: fourCharCode("GRDL"), id: id)
            var hotKeyRef: EventHotKeyRef?
            RegisterEventHotKey(UInt32(keyCode), modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
            hotKeyRefs.append(hotKeyRef)
        }

        // Register modifier+cycleKey to cycle through layouts
        let cycleID = nextID
        nextID += 1
        cycleHotKeyID = cycleID
        let cycleHKID = EventHotKeyID(signature: fourCharCode("GRDL"), id: cycleID)
        RegisterEventHotKey(config.cycleKey.keyCode, modifiers, cycleHKID, GetApplicationEventTarget(), 0, &cycleHotKeyRef)

        // Register Shift+modifier+cycleKey to cycle backwards through layouts
        let reverseID = nextID
        nextID += 1
        cycleReverseHotKeyID = reverseID
        let reverseHKID = EventHotKeyID(signature: fourCharCode("GRDL"), id: reverseID)
        RegisterEventHotKey(config.cycleKey.keyCode, modifiers | UInt32(shiftKey), reverseHKID, GetApplicationEventTarget(), 0, &cycleReverseHotKeyRef)
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref = ref { UnregisterEventHotKey(ref) }
        }
        hotKeyRefs.removeAll()
        hotKeyIDToKeyCode.removeAll()
        if let ref = cycleHotKeyRef { UnregisterEventHotKey(ref) }
        cycleHotKeyRef = nil
        cycleHotKeyID = 0
        if let ref = cycleReverseHotKeyRef { UnregisterEventHotKey(ref) }
        cycleReverseHotKeyRef = nil
        cycleReverseHotKeyID = 0
        nextID = 1
    }

    private func handleHotKey(event: EventRef?) -> OSStatus {
        guard let event = event else { return noErr }
        var hotKeyID = EventHotKeyID()
        GetEventParameter(event,
                          EventParamName(kEventParamDirectObject),
                          EventParamType(typeEventHotKeyID),
                          nil,
                          MemoryLayout<EventHotKeyID>.size,
                          nil,
                          &hotKeyID)
        if hotKeyID.id == cycleHotKeyID {
            onLayoutCycle?(false)
            return noErr
        }
        if hotKeyID.id == cycleReverseHotKeyID {
            onLayoutCycle?(true)
            return noErr
        }

        if let keyCode = hotKeyIDToKeyCode[hotKeyID.id] {
            handleGridKey(keyCode)
        }
        return noErr
    }

    /// Handles a grid hotkey using the key map of the focused window's screen.
    func handleGridKey(_ keyCode: UInt16) {
        // When the HUD is visible, its CGEvent tap handles all key input
        // (with bounding box selection support). Skip here to avoid double-moves.
        if hudController?.isHUDVisible == true { return }

        let focusedScreen = displaySystem.screenForFocusedWindow()
        // Same screen fallback as HUDController.showHUD, so both use the same layout.
        let screen = focusedScreen ?? displaySystem.mainScreen
        guard var layout = config.layoutForScreen(key: screen?.id ?? "") else { return }
        var keyMap = keyMaps[layout.id]
        if layout.isDynamic, let screen {
            layout = layout.resolved(on: screen, using: displaySystem)
            keyMap = KeyMap.build(for: config.keyStyle, columns: layout.columns, rows: layout.rows)
        }
        guard let binding = keyMap?.bindings[keyCode] else { return }

        switch binding {
        case .direct(let cellIndex):
            guard cellIndex < layout.cells.count else { return }
            inputSource.cancelModifierTap()
            if let focusedScreen {
                let frame = WindowMover.frame(for: layout.cells[cellIndex], in: layout, on: focusedScreen)
                displaySystem.moveFocusedWindow(to: frame)
            }

        case .prefix(let children):
            // Hand over to the HUD, which handles the child key.
            inputSource.cancelModifierTap()
            hudController?.showHUDInPrefixMode(children: children)
        }
    }

    // MARK: - Key Code Mapping

    // Spatial key codes: rows of letter keys matching screen grid position
    // Q=12  W=13  E=14  R=15  T=17  Y=16
    // A=0   S=1   D=2   F=3   G=5   H=4
    // Z=6   X=7   C=8   V=9   B=11  N=45
    private static let spatialRows: [[UInt16]] = [
        [12, 13, 14, 15, 17, 16],  // Q W E R T Y
        [0,  1,  2,  3,  5,  4],   // A S D F G H
        [6,  7,  8,  9,  11, 45],  // Z X C V B N
    ]

    private static let spatialLabelsRows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y"],
        ["A", "S", "D", "F", "G", "H"],
        ["Z", "X", "C", "V", "B", "N"],
    ]

    private static let numberRowCodes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    /// Returns key codes for the given style and grid dimensions, in row-major order.
    public static func keyCodes(for style: KeyStyle, columns: Int, rows: Int) -> [UInt16] {
        switch style {
        case .spatial:
            var codes: [UInt16] = []
            for row in 0..<min(rows, spatialRows.count) {
                for col in 0..<min(columns, spatialRows[row].count) {
                    codes.append(spatialRows[row][col])
                }
            }
            return codes
        case .numbers:
            let count = min(columns * rows, numberRowCodes.count)
            return Array(numberRowCodes.prefix(count))
        }
    }

    /// Returns display labels for the given style and grid dimensions, in row-major order.
    public static func keyLabels(for style: KeyStyle, columns: Int, rows: Int) -> [String] {
        switch style {
        case .spatial:
            var labels: [String] = []
            for row in 0..<min(rows, spatialLabelsRows.count) {
                for col in 0..<min(columns, spatialLabelsRows[row].count) {
                    labels.append(spatialLabelsRows[row][col])
                }
            }
            return labels
        case .numbers:
            let count = min(columns * rows, numberRowCodes.count)
            return (1...count).map { "\($0)" }
        }
    }

    private func gridKeyCodes(for layout: GridLayout) -> [Int] {
        return Self.keyCodes(for: config.keyStyle, columns: layout.columns, rows: layout.rows).map { Int($0) }
    }

    /// Returns NSEvent modifier flags matching the configured modifier keys.
    public static func nsModifierFlags(from keys: [String]) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        for key in keys {
            switch key.lowercased() {
            case "ctrl":  flags.insert(.control)
            case "alt":   flags.insert(.option)
            case "cmd":   flags.insert(.command)
            case "shift": flags.insert(.shift)
            default: break
            }
        }
        return flags
    }

    private func carbonModifiers(from keys: [String]) -> UInt32 {
        var mods: UInt32 = 0
        for key in keys {
            switch key.lowercased() {
            case "ctrl":  mods |= UInt32(controlKey)
            case "alt":   mods |= UInt32(optionKey)
            case "cmd":   mods |= UInt32(cmdKey)
            case "shift": mods |= UInt32(shiftKey)
            default: break
            }
        }
        return mods
    }
}

private func fourCharCode(_ string: String) -> OSType {
    assert(string.count == 4)
    var result: OSType = 0
    for char in string.unicodeScalars {
        result = (result << 8) + OSType(char.value)
    }
    return result
}
