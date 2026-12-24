import Foundation
import Combine

/// Observable wrapper around GriddleConfig that persists changes automatically.
public class ConfigStore: ObservableObject {
    @Published public var config: GriddleConfig {
        didSet {
            if let saveURL { config.save(to: saveURL) }
        }
    }

    /// Where changes are persisted. Nil means changes are kept in memory only.
    private let saveURL: URL?

    /// Creates a ConfigStore backed by the user's config file.
    public convenience init() {
        self.init(configURL: GriddleConfig.configURL)
    }

    /// Creates a ConfigStore backed by the config file at `configURL`.
    ///
    /// If the file can't be parsed, defaults are used and the file is left as it is until the
    /// next change. It is copied to `config.invalid.json` first, so that change can't lose it.
    init(configURL: URL) {
        var saveURL: URL? = configURL
        var loaded = GriddleConfig.default
        do {
            if let existing = try GriddleConfig.read(from: configURL) {
                loaded = existing
            } else {
                loaded.save(to: configURL)
            }
        } catch {
            NSLog("Griddle: Could not read \(configURL.path), using defaults: \(error)")
            do {
                try Self.backUpInvalidConfig(at: configURL)
            } catch {
                NSLog("Griddle: Could not back up the config, so changes won't be saved: \(error)")
                saveURL = nil
            }
        }
        loaded.addWindowEdgesIfNew()
        loaded.layouts = Self.sorted(loaded.layouts)
        self.saveURL = saveURL
        self.config = loaded
    }

    /// Creates a ConfigStore with a specific config (no file I/O).
    public init(config: GriddleConfig) {
        self.saveURL = nil
        self.config = config
    }

    static func invalidConfigBackupURL(for configURL: URL) -> URL {
        configURL.deletingLastPathComponent().appendingPathComponent("config.invalid.json")
    }

    private static func backUpInvalidConfig(at url: URL) throws {
        // Write the contents rather than copying the item, so a symlinked config is backed up too.
        try Data(contentsOf: url).write(to: invalidConfigBackupURL(for: url), options: .atomic)
    }

    public var activeLayout: GridLayout? {
        config.layouts.first(where: { $0.id == config.activeLayoutID })
    }

    public func setActiveLayout(id: String) {
        config.activeLayoutID = id
    }

    /// Whether a modifier can be turned off. The last one can't be.
    func canTurnOffModifier(_ key: String) -> Bool {
        config.modifier.activeKeys != [key]
    }

    /// Turns a modifier on or off. Does nothing if that would leave no modifiers.
    func setModifier(_ key: String, isOn: Bool) {
        var keys = config.modifier.keys.filter { $0.lowercased() != key }
        if isOn {
            keys.append(key)
        } else if !canTurnOffModifier(key) {
            return
        }
        config.modifier.keys = keys
    }

    public func addLayout(_ layout: GridLayout) {
        config.layouts.append(layout)
        sortLayouts()
    }

    public func removeLayout(id: String) {
        config.layouts.removeAll(where: { $0.id == id })
        if config.activeLayoutID == id {
            config.activeLayoutID = config.layouts.first?.id ?? ""
        }
        // Remove any screen mappings that reference this layout
        config.screenLayouts = config.screenLayouts.filter { $0.value != id }
        // Remove from per-screen layout pools
        for (key, pool) in config.screenLayoutPools {
            let filtered = pool.filter { $0 != id }
            if filtered.isEmpty {
                config.screenLayoutPools.removeValue(forKey: key)
            } else {
                config.screenLayoutPools[key] = filtered
            }
        }
    }

    /// Resolves the layout for a specific screen, falling back to the global default.
    public func layout(for screen: ScreenInfo) -> GridLayout? {
        config.layoutForScreen(key: screen.id)
    }

    public func setScreenLayout(screen: ScreenInfo, layoutID: String) {
        config.screenLayouts[screen.id] = layoutID
    }

    public func removeScreenLayout(screen: ScreenInfo) {
        config.screenLayouts.removeValue(forKey: screen.id)
    }

    /// Returns the layouts available for a specific screen (pool-filtered or all).
    public func layoutsForScreen(_ screen: ScreenInfo) -> [GridLayout] {
        config.layoutsForScreen(key: screen.id)
    }

    public func setScreenLayoutPool(screen: ScreenInfo, layoutIDs: [String]) {
        config.screenLayoutPools[screen.id] = layoutIDs
    }

    public func clearScreenLayoutPool(screen: ScreenInfo) {
        config.screenLayoutPools.removeValue(forKey: screen.id)
    }

    public func updateLayout(_ layout: GridLayout) {
        guard let index = config.layouts.firstIndex(where: { $0.id == layout.id }) else { return }
        config.layouts[index] = layout
    }

    /// Sets the fewest columns and rows a layout that follows window edges can have.
    func setSmallestGrid(layoutID: String, columns: Int, rows: Int) {
        guard let index = config.layouts.firstIndex(where: { $0.id == layoutID && $0.isDynamic }) else { return }
        let old = config.layouts[index]
        var layout = GridLayout.uniform(id: old.id, name: old.name, columns: columns, rows: rows)
        layout.kind = old.kind
        config.layouts[index] = layout
    }

    public func renameLayout(id: String, name: String) {
        guard let index = config.layouts.firstIndex(where: { $0.id == id }) else { return }
        config.layouts[index].name = name
        sortLayouts()
    }

    private func sortLayouts() {
        config.layouts = Self.sorted(config.layouts)
    }

    private static func sorted(_ layouts: [GridLayout]) -> [GridLayout] {
        layouts.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func setColumnWeight(layoutID: String, index: Int, value: Double) {
        guard let li = config.layouts.firstIndex(where: { $0.id == layoutID }) else { return }
        if config.layouts[li].columnWeights == nil {
            config.layouts[li].columnWeights = Array(repeating: 1.0, count: config.layouts[li].columns)
        }
        config.layouts[li].columnWeights![index] = max(0.1, value)
    }

    public func setRowWeight(layoutID: String, index: Int, value: Double) {
        guard let li = config.layouts.firstIndex(where: { $0.id == layoutID }) else { return }
        if config.layouts[li].rowWeights == nil {
            config.layouts[li].rowWeights = Array(repeating: 1.0, count: config.layouts[li].rows)
        }
        config.layouts[li].rowWeights![index] = max(0.1, value)
    }

    public func resetWeights(layoutID: String) {
        guard let li = config.layouts.firstIndex(where: { $0.id == layoutID }) else { return }
        config.layouts[li].columnWeights = nil
        config.layouts[li].rowWeights = nil
    }

    public func cycleLayout(on screen: ScreenInfo? = nil, reverse: Bool = false) {
        let pool: [GridLayout]
        let currentID: String

        if let screen = screen {
            pool = config.layoutsForScreen(key: screen.id)
            currentID = config.screenLayouts[screen.id] ?? config.activeLayoutID
        } else {
            pool = config.layouts
            currentID = config.activeLayoutID
        }

        guard pool.count > 1 else { return }
        let currentIndex = pool.firstIndex(where: { $0.id == currentID }) ?? 0
        let delta = reverse ? -1 : 1
        let nextID = pool[(currentIndex + delta + pool.count) % pool.count].id

        if let screen = screen {
            config.screenLayouts[screen.id] = nextID
        } else {
            config.activeLayoutID = nextID
        }
    }
}
