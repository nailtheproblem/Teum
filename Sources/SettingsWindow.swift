import AppKit

final class SettingsWindow: NSWindow, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onSave: ((AppLanguage, MiniTimerMode, [String: String]) -> Void)?
    var onClose: (() -> Void)?

    private let onboarding: Bool
    private var language: AppLanguage
    private var selection: WorkAppSelection
    private var loading = true
    private enum Row {
        case group(WorkAppCategory, [WorkApp])
        case app(WorkApp)
    }
    private var rows: [Row] = []
    private var scope = Scope.all
    private var sidebar: [ScopeButton] = []
    private let languageLabel = NSTextField(labelWithString: "")
    private let languagePicker = NSPopUpButton()
    private let timerLabel = NSTextField(labelWithString: "")
    private let timerPicker = NSSegmentedControl()
    private let timerExample = NSTextField(labelWithString: "")
    private let heading = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let search = NSSearchField()
    private let table = AppTable()
    private let empty = NSTextField(labelWithString: "")
    private let add = NSButton()
    private let cancel = NSButton()
    private let save = NSButton()

    init(selected: [String: String], onboarding: Bool, language: AppLanguage, mode: MiniTimerMode,
         discover: @escaping () -> [WorkApp]) {
        self.onboarding = onboarding
        self.language = language
        selection = WorkAppSelection(selected: selected)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 688, height: 670),
                   styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        delegate = self
        let content = contentView!
        func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            view.frame = NSRect(x: x, y: y, width: width, height: height)
            content.addSubview(view)
        }

        languageLabel.font = .systemFont(ofSize: 13, weight: .medium)
        place(languageLabel, 22, 632, 180, 20)
        languagePicker.addItems(withTitles: ["System", "한국어", "English"])
        languagePicker.target = self
        languagePicker.action = #selector(changeLanguage)
        place(languagePicker, 480, 625, 190, 32)
        timerLabel.font = languageLabel.font
        place(timerLabel, 22, 595, 180, 20)
        timerPicker.segmentCount = MiniTimerMode.allCases.count
        timerPicker.trackingMode = .selectOne
        timerPicker.segmentDistribution = .fillEqually
        timerPicker.selectedSegment = MiniTimerMode.allCases.firstIndex(of: mode)!
        timerPicker.target = self
        timerPicker.action = #selector(updateTimerExample)
        place(timerPicker, 208, 590, 458, 30)
        timerExample.font = .systemFont(ofSize: 12)
        timerExample.textColor = .secondaryLabelColor
        place(timerExample, 210, 569, 454, 18)
        let divider = NSBox()
        divider.boxType = .separator
        place(divider, 24, 556, 640, 1)

        heading.font = .systemFont(ofSize: 21, weight: .bold)
        place(heading, 22, 519, 456, 30)
        detail.textColor = .secondaryLabelColor
        place(detail, 22, 493, 640, 22)
        search.delegate = self
        place(search, 210, 452, 454, 26)
        let scopes: [Scope] = [.all, .selected] + WorkAppCategory.allCases.map { .category($0) }
        for (index, scope) in scopes.enumerated() {
            let button = ScopeButton(scope)
            button.target = self
            button.action = #selector(changeScope)
            let y = 446 - 33 * CGFloat(index) - (index >= 2 ? 14 : 0)
            place(button, 18, y, 178, 32)
            sidebar.append(button)
        }
        let separator = NSBox()
        separator.boxType = .separator
        place(separator, 28, 406, 158, 1)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        place(scroll, 210, 66, 454, 374)
        let column = NSTableColumn(identifier: .init("app"))
        column.width = scroll.contentSize.width
        table.addTableColumn(column)
        table.headerView = nil
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.rowHeight = 36
        table.intercellSpacing = .zero
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clickRow)
        table.allowsColumnReordering = false
        table.toggleSelection = { [weak self] row in self?.toggle(row) }
        scroll.documentView = table
        empty.alignment = .center
        empty.textColor = .secondaryLabelColor
        place(empty, 222, 241, 430, 22)

        for button in [add, cancel, save] {
            button.bezelStyle = .rounded
            button.target = self
        }
        add.image = symbol("plus", size: 11)
        add.imagePosition = .imageLeading
        add.action = #selector(addApps)
        place(add, 17, 14, 176, 36)
        cancel.action = #selector(performClose(_:))
        cancel.keyEquivalent = "\u{1b}"
        place(cancel, 454, 14, 102, 36)
        save.keyEquivalent = "\r"
        save.action = #selector(commit)
        save.bezelColor = .workInk
        place(save, 558, 14, 112, 36)
        initialFirstResponder = search
        translate()
        center()

        DispatchQueue.global(qos: .userInitiated).async {
            let apps = discover()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.selection.merge(apps)
                self.loading = false
                self.reload()
            }
        }
    }

    private func translate() {
        let text = language.text
        title = onboarding ? text("Set Up Teum", "Teum 시작하기") : text("Teum Settings", "Teum 설정")
        languageLabel.stringValue = text("Language", "언어")
        languagePicker.setAccessibilityLabel(languageLabel.stringValue)
        languagePicker.item(at: 0)?.title = text("System Default", "시스템 설정")
        languagePicker.selectItem(at: AppLanguage.allCases.firstIndex(of: language)!)
        timerLabel.stringValue = text("Mini timer", "미니 타이머")
        timerPicker.setAccessibilityLabel(timerLabel.stringValue)
        for (index, mode) in MiniTimerMode.allCases.enumerated() {
            timerPicker.setLabel(mode.title(language), forSegment: index)
        }
        updateTimerExample()
        heading.stringValue = onboarding ? text("Choose work apps", "업무 앱 선택") : text("Work apps", "업무 앱")
        detail.stringValue = text("The timer starts automatically when a selected app is in use.",
                                  "선택한 앱을 사용하면 타이머가 자동으로 시작됩니다.")
        search.placeholderString = text("Search apps", "앱 검색")
        search.setAccessibilityLabel(search.placeholderString)
        table.setAccessibilityLabel(heading.stringValue)
        add.title = text("Add Another App…", "다른 앱 추가…")
        cancel.title = onboarding ? text("Later", "나중에") : text("Cancel", "취소")
        save.title = onboarding ? text("Get Started", "시작하기") : text("Save", "저장")
        reload()
    }

    @objc private func changeLanguage() {
        language = AppLanguage.allCases[languagePicker.indexOfSelectedItem]
        translate()
    }

    private var timerMode: MiniTimerMode { MiniTimerMode.allCases[timerPicker.selectedSegment] }

    @objc private func updateTimerExample() {
        let example: String
        switch timerMode {
        case .elapsed: example = "67:00"
        case .desk: example = "57:00"
        case .current: example = "07:00"
        }
        timerExample.stringValue = language.text("50 min at desk · 10 min break · 7 min at desk",
                                                "50분 사용 · 10분 휴식 · 7분 사용") + "  →  " + example
        timerPicker.setAccessibilityHelp(timerExample.stringValue)
    }

    @objc private func addApps() {
        let apps = WorkApp.choose(language: language)
        guard !apps.isEmpty else { return }
        selection.merge(apps, select: true)
        search.stringValue = ""
        scope = .selected
        filterChanged()
    }

    @objc private func commit() {
        onSave?(language, timerMode, selection.selected)
        close()
    }

    func windowWillClose(_ notification: Notification) { onClose?() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": close(); return true
            case "f": makeFirstResponder(search); return true
            case "a": search.currentEditor()?.selectAll(nil); return true
            case "v": search.currentEditor()?.paste(nil); return true
            case "c": search.currentEditor()?.copy(nil); return true
            case "x": search.currentEditor()?.cut(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    func controlTextDidChange(_ obj: Notification) { filterChanged() }

    @objc private func changeScope(_ sender: ScopeButton) {
        scope = sender.scope
        filterChanged()
    }

    private func filterChanged() {
        reload()
        if !rows.isEmpty { table.scrollRowToVisible(0) }
    }

    private func reload() {
        let count = selection.selected.count
        let counts = selection.counts
        for button in sidebar {
            button.update(language, counts: counts, selected: count, active: scope == button.scope)
        }
        save.isEnabled = !onboarding || count > 0
        let apps = selection.rows(query: search.stringValue, selectedOnly: scope == .selected, category: scope.category)
        let groups = Dictionary(grouping: apps, by: \.category)
        rows.removeAll(keepingCapacity: true)
        for category in WorkAppCategory.allCases {
            guard let matches = groups[category] else { continue }
            rows.append(.group(category, matches))
            rows.append(contentsOf: matches.map(Row.app))
        }
        table.reloadData()
        empty.isHidden = !rows.isEmpty
        if loading {
            empty.stringValue = language.text("Finding apps…", "앱을 찾는 중…")
        } else if scope == .selected && count == 0 {
            empty.stringValue = language.text("No apps selected", "선택한 앱 없음")
        } else {
            empty.stringValue = language.text("No matching apps", "일치하는 앱 없음")
        }
    }

    @objc private func clickRow() { toggle(table.clickedRow) }
    @objc private func clickCheckbox(_ sender: NSButton) { toggle(table.row(for: sender)) }

    private func toggle(_ index: Int) {
        guard rows.indices.contains(index), case .app(let app) = rows[index] else { return }
        selection.toggle(app)
        reload()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case let .group(category, apps):
            let header = tableView.makeView(withIdentifier: GroupCell.id, owner: self) as? GroupCell ?? GroupCell()
            let title = category.title(language)
            let allSelected = apps.allSatisfy { selection.selected[$0.id] != nil }
            header.name.stringValue = "\(title)  ·  \(apps.count)"
            header.action.title = allSelected ? language.text("Deselect All", "모두 해제") : language.text("Select All", "모두 선택")
            header.action.setAccessibilityLabel(title + " " + header.action.title)
            header.action.target = self
            header.action.action = #selector(toggleGroup)
            return header
        case .app(let app):
            return appCell(tableView, app)
        }
    }

    @objc private func toggleGroup(_ sender: NSButton) {
        let row = table.row(for: sender)
        guard rows.indices.contains(row), case .group(_, let apps) = rows[row] else { return }
        let select = apps.contains { selection.selected[$0.id] == nil }
        selection.setSelected(select, for: apps)
        reload()
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .group = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        !self.tableView(tableView, isGroupRow: row)
    }

    private func appCell(_ tableView: NSTableView, _ app: WorkApp) -> AppCell {
        let cell = tableView.makeView(withIdentifier: AppCell.id, owner: self) as? AppCell ?? AppCell()
        cell.checkbox.target = self
        cell.checkbox.action = #selector(clickCheckbox)
        cell.checkbox.state = selection.selected[app.id] == nil ? .off : .on
        cell.checkbox.setAccessibilityLabel(app.name)
        cell.name.stringValue = app.name
        cell.icon.image = app.icon(size: 26)
        cell.toolTip = app.id
        return cell
    }
}

private final class AppTable: NSTableView {
    var toggleSelection: ((Int) -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " ", selectedRow >= 0 {
            toggleSelection?(selectedRow)
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class AppCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("work-app")
    let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let icon = NSImageView()
    let name = NSTextField(labelWithString: "")

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 440, height: 36))
        identifier = Self.id
        checkbox.frame = NSRect(x: 10, y: 8, width: 20, height: 20)
        icon.frame = NSRect(x: 40, y: 5, width: 26, height: 26)
        icon.imageScaling = .scaleProportionallyUpOrDown
        name.frame = NSRect(x: 76, y: 8, width: 346, height: 20)
        name.lineBreakMode = .byTruncatingTail
        name.autoresizingMask = [.width]
        [checkbox, icon, name].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }
}

private enum Scope: Equatable {
    case all, selected, category(WorkAppCategory)

    var category: WorkAppCategory? {
        if case .category(let value) = self { return value }
        return nil
    }
}

private final class ScopeButton: NSButton {
    let scope: Scope
    private var count = ""
    private var active = false

    init(_ scope: Scope) {
        self.scope = scope
        super.init(frame: .zero)
        isBordered = false
        let glyph: String
        switch scope {
        case .all: glyph = "square.grid.2x2.fill"
        case .selected: glyph = "checkmark.square"
        case .category(let category): glyph = category.symbolName
        }
        image = symbol(glyph, size: 14)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    func update(_ language: AppLanguage, counts: [WorkAppCategory: Int], selected: Int, active: Bool) {
        self.active = active
        switch scope {
        case .all:
            title = language.text("All apps", "전체 앱")
            count = String(counts.values.reduce(0, +))
        case .selected:
            title = language.text("Selected", "선택됨")
            count = String(selected)
        case .category(let category):
            title = category.title(language)
            count = String(counts[category, default: 0])
        }
        setAccessibilityLabel(title + ", " + count)
        setAccessibilitySelected(active)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if active || isHighlighted {
            NSColor.workInk.withAlphaComponent(isHighlighted ? 0.22 : 0.13).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        }
        let tint: NSColor = active ? .workInk : .secondaryLabelColor
        if let image = image?.withSymbolConfiguration(.init(paletteColors: [active ? tint : .labelColor])) {
            let size = image.size
            let rect = NSRect(x: 19 - size.width / 2, y: (bounds.height - size.height) / 2,
                              width: size.width, height: size.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                       hints: nil)
        }
        let style: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: active ? .semibold : .regular),
            .foregroundColor: NSColor.labelColor
        ]
        (title as NSString).draw(at: NSPoint(x: 36, y: 8), withAttributes: style)
        let digits: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: tint
        ]
        let width = (count as NSString).size(withAttributes: digits).width
        (count as NSString).draw(at: NSPoint(x: bounds.width - width - 10, y: 9), withAttributes: digits)
    }
}

private final class GroupCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("app-category")
    let name = NSTextField(labelWithString: "")
    let action = NSButton()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 440, height: 36))
        identifier = Self.id
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.frame = NSRect(x: 10, y: 8, width: 265, height: 20)
        action.isBordered = false
        action.font = .systemFont(ofSize: 12, weight: .medium)
        action.contentTintColor = .workInk
        action.alignment = .right
        action.frame = NSRect(x: 320, y: 5, width: 106, height: 26)
        action.autoresizingMask = [.minXMargin]
        addSubview(name)
        addSubview(action)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }
}
