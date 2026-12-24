import SwiftUI
import ServiceManagement

public struct SettingsView: View {
    @ObservedObject var configStore: ConfigStore
    var hotkeyManager: HotkeyManager
    var screens: [ScreenInfo]

    public init(configStore: ConfigStore, hotkeyManager: HotkeyManager, screens: [ScreenInfo],
                manageLayoutsExpanded: Bool = false, proportionsExpanded: Bool = false,
                hotkeysExpanded: Bool = false) {
        self.configStore = configStore
        self.hotkeyManager = hotkeyManager
        self.screens = screens
        self._manageLayoutsExpanded = State(initialValue: manageLayoutsExpanded)
        self._proportionsExpanded = State(initialValue: proportionsExpanded)
        self._hotkeysExpanded = State(initialValue: hotkeysExpanded)
    }

    @State private var newCols = 3
    @State private var newRows = 2
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var editingLayoutID: String?
    @State private var editingName: String = ""
    @State private var manageLayoutsExpanded: Bool
    @State private var proportionsExpanded: Bool
    @State private var hotkeysExpanded: Bool
    @State private var expandedScreenIDs: Set<String> = []

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("Layout")
                SettingsCard { layoutRows }
            }

            DisclosureSection(isExpanded: $hotkeysExpanded, spacing: 6) {
                SettingsCard { hotkeyRows }
            } label: {
                sectionTitle("Hotkeys")
            }

            VStack(alignment: .leading, spacing: 6) {
                sectionTitle("General")
                SettingsCard { generalRows }
            }

            HStack {
                Text("Griddle \(Self.versionLabel(info: Bundle.main.infoDictionary ?? [:]))")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Quit Griddle") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.headline)
    }

    // MARK: - Layout Section

    @ViewBuilder
    private var layoutRows: some View {
        if let layout = configStore.activeLayout {
            if layout.isDynamic {
                Text("The grid lines up with the edges of your other windows each time you open it.")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                GridPreviewView(
                    layout: layout,
                    keyLabels: KeyMap.build(for: configStore.config.keyStyle, columns: layout.columns, rows: layout.rows).labels
                )
                .frame(height: 100)
            }
        }

        SettingsRow("Default layout") {
            Picker("Default layout", selection: Binding(
                get: { configStore.config.activeLayoutID },
                set: { id in
                    configStore.setActiveLayout(id: id)
                    hotkeyManager.update(config: configStore.config)
                }
            )) {
                ForEach(configStore.config.layouts) { layout in
                    Text(layout.displayName).tag(layout.id)
                }
            }
        }

        screenLayoutRows

        if let layout = configStore.activeLayout, !layout.isDynamic {
            Divider()
            DisclosureSection(isExpanded: $proportionsExpanded) {
                proportions(of: layout)
            } label: {
                Text("Proportions")
            }
        }

        Divider()
        DisclosureSection(isExpanded: $manageLayoutsExpanded) {
            manageLayouts
        } label: {
            Text("Manage Layouts")
        }
    }

    // MARK: - Proportions

    @ViewBuilder
    private func proportions(of layout: GridLayout) -> some View {
        VStack(spacing: 6) {
            ForEach(0..<layout.columns, id: \.self) { col in
                weightSlider("Column \(col + 1)", value: Binding(
                    get: { layout.columnWeights?[col] ?? 1.0 },
                    set: { val in
                        configStore.setColumnWeight(layoutID: layout.id, index: col, value: val)
                        hotkeyManager.update(config: configStore.config)
                    }
                ))
            }
            ForEach(0..<layout.rows, id: \.self) { row in
                weightSlider("Row \(row + 1)", value: Binding(
                    get: { layout.rowWeights?[row] ?? 1.0 },
                    set: { val in
                        configStore.setRowWeight(layoutID: layout.id, index: row, value: val)
                        hotkeyManager.update(config: configStore.config)
                    }
                ))
                .padding(.top, row == 0 ? 6 : 0)
            }

            HStack {
                Spacer()
                Button("Make Equal") {
                    configStore.resetWeights(layoutID: layout.id)
                    hotkeyManager.update(config: configStore.config)
                }
                .disabled(!layout.hasCustomWeights)
            }
        }
        .font(.subheadline)
        .controlSize(.small)
    }

    private func weightSlider(_ title: String, value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 56, alignment: .leading)
            // Rounded here because a Slider with a step draws a tick mark for every step.
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: { newValue in
                    var target = newValue
                    // Without a step, an arrow key moves the slider by 0.2. Make it 0.1.
                    if let event = NSApp.currentEvent, event.type == .keyDown, (123...126).contains(event.keyCode) {
                        target = value.wrappedValue + (newValue > value.wrappedValue ? 0.1 : -0.1)
                    }
                    let rounded = min(max((target * 10).rounded() / 10, 0.1), 5.0)
                    // Every change saves the config, so skip the ones that round to the same value.
                    if rounded != value.wrappedValue { value.wrappedValue = rounded }
                }
            ), in: 0.1...5.0) {
                Text(title)
            }
            .labelsHidden()
            Text(String(format: "%.1f", value.wrappedValue))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .frame(width: 24, alignment: .trailing)
        }
    }

    // MARK: - Manage Layouts

    @ViewBuilder
    private var manageLayouts: some View {
        VStack(spacing: 8) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(configStore.config.layouts) { layout in
                        layoutRow(layout)
                        if layout.isDynamic { smallestGridRow(layout) }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 156)

            if !configStore.config.layouts.contains(where: \.isDynamic) {
                Button("Add Window Edges") {
                    configStore.addLayout(.windowEdges)
                    hotkeyManager.update(config: configStore.config)
                }
                .help("Add a layout that lines up with your other windows")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            Divider()
            HStack(spacing: 12) {
                Text("New:")
                Stepper("\(newCols) \(newCols == 1 ? "column" : "columns")", value: $newCols, in: 1...6)
                Stepper("\(newRows) \(newRows == 1 ? "row" : "rows")", value: $newRows, in: 1...4)
                Spacer()
                Button("Add") { addLayout() }
                    .help("Add a \(newCols)×\(newRows) layout")
            }
        }
        .font(.subheadline)
        .controlSize(.small)
    }

    private func layoutRow(_ layout: GridLayout) -> some View {
        let isActive = layout.id == configStore.config.activeLayoutID
        return HStack(spacing: 10) {
            if editingLayoutID == layout.id {
                TextField("Name", text: $editingName, onCommit: {
                    let trimmed = editingName.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        configStore.renameLayout(id: layout.id, name: trimmed)
                    }
                    editingLayoutID = nil
                })
                .onExitCommand { editingLayoutID = nil }
                .textFieldStyle(.roundedBorder)
                .padding(.leading, 18)
            } else {
                Button {
                    configStore.setActiveLayout(id: layout.id)
                    hotkeyManager.update(config: configStore.config)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .foregroundColor(.accentColor)
                            .opacity(isActive ? 1 : 0)
                            .frame(width: 12)
                        Text(layout.displayName)

                        let dims = "\(layout.columns)×\(layout.rows)"
                        if !layout.isDynamic && layout.name != dims && !layout.name.hasPrefix(dims) {
                            Text(dims)
                                .foregroundColor(.secondary)
                        }
                        if isDuplicate(layout) {
                            Text("Duplicate")
                                .foregroundColor(.orange)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isActive ? .isSelected : [])

                Button {
                    editingName = layout.name
                    editingLayoutID = layout.id
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .help("Rename")
                .accessibilityLabel("Rename \(layout.displayName)")
            }

            if configStore.config.layouts.count > 1 {
                Button(role: .destructive) {
                    configStore.removeLayout(id: layout.id)
                    hotkeyManager.update(config: configStore.config)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .help("Remove")
                .accessibilityLabel("Remove \(layout.displayName)")
            }
        }
    }

    /// Shown under the layout it belongs to, lined up with its name.
    private func smallestGridRow(_ layout: GridLayout) -> some View {
        HStack(spacing: 12) {
            Text("At least")
            Stepper("\(layout.columns) \(layout.columns == 1 ? "column" : "columns")", value: Binding(
                get: { layout.columns },
                set: { setSmallestGrid(of: layout, columns: $0, rows: layout.rows) }
            ), in: 1...WindowEdgeGrid.maxColumns)
            Stepper("\(layout.rows) \(layout.rows == 1 ? "row" : "rows")", value: Binding(
                get: { layout.rows },
                set: { setSmallestGrid(of: layout, columns: layout.columns, rows: $0) }
            ), in: 1...WindowEdgeGrid.maxRows)
            Spacer()
        }
        .foregroundColor(.secondary)
        .padding(.leading, 18)
        .help("When your windows give fewer than this, the biggest cells are split evenly")
    }

    private func setSmallestGrid(of layout: GridLayout, columns: Int, rows: Int) {
        configStore.setSmallestGrid(layoutID: layout.id, columns: columns, rows: rows)
        hotkeyManager.update(config: configStore.config)
    }

    private func addLayout() {
        let id = "\(newCols)x\(newRows)_\(Int(Date().timeIntervalSince1970))"
        let existingCount = configStore.config.layouts.filter { !$0.isDynamic && $0.columns == newCols && $0.rows == newRows }.count
        let name = existingCount > 0 ? "\(newCols)×\(newRows) (\(existingCount + 1))" : "\(newCols)×\(newRows)"
        let layout = GridLayout.uniform(id: id, name: name, columns: newCols, rows: newRows)
        configStore.addLayout(layout)
        configStore.setActiveLayout(id: id)
        hotkeyManager.update(config: configStore.config)
    }

    // MARK: - Hotkeys Section

    @ViewBuilder
    private var hotkeyRows: some View {
        SettingsRow("Modifiers") {
            HStack(spacing: 6) {
                ForEach(GriddleConfig.ModifierConfig.supportedKeys, id: \.self) { key in
                    let canTurnOff = configStore.canTurnOffModifier(key)
                    Toggle(isOn: Binding(
                        get: { configStore.config.modifier.activeKeys.contains(key) },
                        set: { isOn in
                            configStore.setModifier(key, isOn: isOn)
                            hotkeyManager.update(config: configStore.config)
                        }
                    )) {
                        Image(systemName: Self.modifierSymbol(key)).frame(width: 18, height: 14)
                    }
                    .toggleStyle(.button)
                    .disabled(!canTurnOff)
                    .help(canTurnOff ? Self.modifierName(key) : "At least one modifier is needed. Turn on another one first.")
                    .accessibilityLabel(Self.modifierName(key))
                }
            }
        }

        Divider()
        SettingsRow("Cell keys") {
            Picker("Cell keys", selection: Binding(
                get: { configStore.config.keyStyle },
                set: { style in
                    configStore.config.keyStyle = style
                    hotkeyManager.update(config: configStore.config)
                }
            )) {
                Text("Spatial (Q/W/E)").tag(KeyStyle.spatial)
                Text("Numbers (1–9)").tag(KeyStyle.numbers)
            }
        }

        Divider()
        SettingsRow("Cycle layouts") {
            Picker("Cycle layouts", selection: Binding(
                get: { configStore.config.cycleKey },
                set: { key in
                    configStore.config.cycleKey = key
                    hotkeyManager.update(config: configStore.config)
                }
            )) {
                ForEach(CycleKey.allCases, id: \.self) { key in
                    Text(key.displayName).tag(key)
                }
            }
        }

        Divider()
        SettingsRow("Resize") {
            Picker("Resize", selection: Binding(
                get: { configStore.config.resizeMode },
                set: { mode in configStore.config.resizeMode = mode }
            )) {
                Text("Up/Right grows").tag(ResizeMode.classic)
                Text("Arrow moves border").tag(ResizeMode.directional)
            }
        }

        Divider()
        let modifiers = GriddleConfig.ModifierConfig.supportedKeys
            .filter { configStore.config.modifier.activeKeys.contains($0) }
            .map(Self.modifierName).joined(separator: "-")
        Text("Tap \(modifiers) to show the grid. Hold and press a cell key to move the window straight away.")
            .font(.subheadline)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func modifierSymbol(_ key: String) -> String {
        ["ctrl": "control", "alt": "option", "cmd": "command"][key] ?? "questionmark"
    }

    static func modifierName(_ key: String) -> String {
        ["ctrl": "Control", "alt": "Option", "cmd": "Command"][key] ?? key
    }

    // MARK: - General Section

    @ViewBuilder
    private var generalRows: some View {
        SettingsRow("Overlay theme") {
            Picker("Overlay theme", selection: Binding(
                get: { configStore.config.hudTheme },
                set: { theme in
                    configStore.config.hudTheme = theme
                }
            )) {
                Text("System").tag(HUDTheme.system)
                Text("Green").tag(HUDTheme.green)
                Text("High Contrast").tag(HUDTheme.highContrast)
                Text("Purple").tag(HUDTheme.purple)
                Text("Orange").tag(HUDTheme.orange)
            }
        }

        Divider()
        SettingsRow("Launch at login") {
            Toggle("Launch at login", isOn: $launchAtLogin)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .onChange(of: launchAtLogin) { newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {
                        NSLog("Griddle: Failed to update launch-at-login: \(error)")
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
        }
    }

    // MARK: - Version

    /// Release builds show their version; local builds show when `build.sh` built them.
    static func versionLabel(info: [String: Any]) -> String {
        if let v = info["CFBundleShortVersionString"] as? String, !v.isEmpty {
            return "v\(v)"
        }
        if let date = info["GriddleBuildDate"] as? String, !date.isEmpty {
            return "dev (built \(date))"
        }
        return "dev"
    }

    // MARK: - Duplicate Detection

    private func isDuplicate(_ layout: GridLayout) -> Bool {
        guard !layout.isDynamic else { return false }
        let colWeights = layout.normalizedColumnWeights()
        let rowWeights = layout.normalizedRowWeights()
        return configStore.config.layouts.contains { other in
            other.id != layout.id
                && !other.isDynamic
                && other.columns == layout.columns
                && other.rows == layout.rows
                && other.normalizedColumnWeights().elementsEqual(colWeights, by: { abs($0 - $1) < 0.001 })
                && other.normalizedRowWeights().elementsEqual(rowWeights, by: { abs($0 - $1) < 0.001 })
        }
    }

    // MARK: - Per-Screen Rows

    @ViewBuilder
    private var screenLayoutRows: some View {
        if screens.count > 1 {
            ForEach(screens) { screen in
                let screenLayouts = configStore.config.layoutsForScreen(key: screen.id)
                let hasCustomPool = configStore.config.screenLayoutPools[screen.id] != nil

                Divider()
                DisclosureSection(isExpanded: Binding(
                    get: { expandedScreenIDs.contains(screen.id) },
                    set: { isOn in
                        if isOn { expandedScreenIDs.insert(screen.id) } else { expandedScreenIDs.remove(screen.id) }
                    }
                )) {
                    let useAll = Binding(
                        get: { !hasCustomPool },
                        set: { isOn in
                            if isOn {
                                configStore.clearScreenLayoutPool(screen: screen)
                                configStore.removeScreenLayout(screen: screen)
                            } else {
                                configStore.setScreenLayoutPool(screen: screen, layoutIDs: configStore.config.layouts.map(\.id))
                            }
                            hotkeyManager.update(config: configStore.config)
                        }
                    )
                    Toggle("Use all layouts", isOn: useAll)

                    if hasCustomPool {
                        ForEach(configStore.config.layouts) { layout in
                            Toggle(layout.name, isOn: Binding(
                                get: {
                                    configStore.config.screenLayoutPools[screen.id]?.contains(layout.id) ?? true
                                },
                                set: { isOn in
                                    var pool = configStore.config.screenLayoutPools[screen.id] ?? configStore.config.layouts.map(\.id)
                                    if isOn {
                                        if !pool.contains(layout.id) { pool.append(layout.id) }
                                    } else {
                                        pool.removeAll { $0 == layout.id }
                                    }
                                    if Set(pool) == Set(configStore.config.layouts.map(\.id)) {
                                        configStore.clearScreenLayoutPool(screen: screen)
                                        configStore.removeScreenLayout(screen: screen)
                                    } else if pool.isEmpty {
                                        return
                                    } else {
                                        configStore.setScreenLayoutPool(screen: screen, layoutIDs: pool)
                                        if let current = configStore.config.screenLayouts[screen.id],
                                           !pool.contains(current) {
                                            configStore.setScreenLayout(screen: screen, layoutID: pool.first!)
                                        }
                                    }
                                    hotkeyManager.update(config: configStore.config)
                                }
                            ))
                        }
                    }
                } label: {
                    Text(screen.localizedName).lineLimit(1)
                } accessory: {
                    FittedControl {
                        Picker("Layout for \(screen.localizedName)", selection: Binding(
                            get: {
                                configStore.config.screenLayouts[screen.id] ?? ""
                            },
                            set: { id in
                                if id.isEmpty {
                                    configStore.removeScreenLayout(screen: screen)
                                } else {
                                    configStore.setScreenLayout(screen: screen, layoutID: id)
                                }
                                hotkeyManager.update(config: configStore.config)
                            }
                        )) {
                            Text("Default").tag("")
                            ForEach(screenLayouts) { layout in
                                Text(layout.displayName).tag(layout.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Building blocks

/// A rounded box of settings rows, like the ones in System Settings.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// A label on the left with its control lined up on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(title)
                .lineLimit(1)
                .layoutPriority(2)
                .accessibilityHidden(true) // The control carries the same label
            Spacer(minLength: 0)
            FittedControl { control }
        }
    }
}

/// A control at its natural width, or narrower if that would squash the label next to it.
struct FittedControl<Control: View>: View {
    @ViewBuilder var control: () -> Control

    var body: some View {
        NaturalWidthLayout { control() }
            .labelsHidden()
            .layoutPriority(1)
    }
}

/// Does the same job as ViewThatFits, which made opening a section take hundreds of milliseconds.
private struct NaturalWidthLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let control = subviews.first else { return .zero }
        let natural = control.sizeThatFits(.unspecified)
        guard let width = proposal.width, width < natural.width else { return natural }
        return control.sizeThatFits(ProposedViewSize(width: width, height: natural.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Like DisclosureGroup, but the arrow and label are one button. DisclosureGroup only makes the
/// arrow focusable, so its focus ring cuts into the label.
struct DisclosureSection<Content: View, LabelView: View, Accessory: View>: View {
    @Binding var isExpanded: Bool
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content
    @ViewBuilder var label: () -> LabelView
    /// Controls at the end of the header, kept outside the button.
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack {
                Button {
                    isExpanded.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.right")
                            .font(.caption2.bold())
                            .foregroundColor(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 8)
                        label()
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, -3) // Keep the arrow lined up with the controls around it
                .accessibilityValue(isExpanded ? "expanded" : "collapsed")
                .layoutPriority(2)
                Spacer(minLength: 0)
                accessory()
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) { content() }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

extension DisclosureSection where Accessory == EmptyView {
    init(isExpanded: Binding<Bool>, spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content,
         @ViewBuilder label: @escaping () -> LabelView) {
        self.init(isExpanded: isExpanded, spacing: spacing, content: content, label: label, accessory: { EmptyView() })
    }
}

// MARK: - Grid preview

struct GridPreviewView: View {
    let layout: GridLayout
    var keyLabels: [String]?

    var body: some View {
        GeometryReader { geo in
            let colOffsets = layout.columnOffsets()
            let rowOffsets = layout.rowOffsets()

            ZStack {
                ForEach(Array(layout.cells.enumerated()), id: \.offset) { index, cell in
                    let x = CGFloat(colOffsets[cell.col]) * geo.size.width
                    let y = CGFloat(rowOffsets[cell.row]) * geo.size.height
                    let w = CGFloat(colOffsets[cell.col + cell.colSpan] - colOffsets[cell.col]) * geo.size.width
                    let h = CGFloat(rowOffsets[cell.row + cell.rowSpan] - rowOffsets[cell.row]) * geo.size.height
                    let label = (keyLabels != nil && index < keyLabels!.count) ? keyLabels![index] : "\(index + 1)"

                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.accentColor.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.accentColor, lineWidth: 1)
                        )
                        .overlay(
                            Text(label)
                                .font(label.count > 2 ? .system(size: 8) : .caption2)
                                .foregroundColor(.secondary)
                        )
                        .frame(width: w - 4, height: h - 4)
                        .position(x: x + w / 2, y: y + h / 2)
                }
            }
        }
    }
}
