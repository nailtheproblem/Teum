import AppKit

@main struct SettingsChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let suite = "Teum.settings-tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        func bundle(_ path: String, id: String, agent: Bool = false) throws {
            let contents = directory.appendingPathComponent(path + ".app/Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            var info: [String: Any] = ["CFBundleIdentifier": id, "CFBundlePackageType": "APPL", "LSUIElement": agent]
            if id == "test.editor" { info["LSApplicationCategoryType"] = "public.app-category.developer-tools" }
            if id == "test.notes" { info["LSApplicationCategoryType"] = "public.app-category.productivity" }
            let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
        try bundle("Editor", id: "test.editor")
        try bundle("Editor.app/Contents/Helper", id: "test.helper")
        try bundle("Utilities/Notes", id: "test.notes")
        try bundle("Background", id: "test.agent", agent: true)
        let installed = WorkApp.installed(in: [directory])
        precondition(Set(installed.map(\.id)) == ["test.editor", "test.notes"])
        var draft = WorkAppSelection(selected: ["test.absent": "Offline", "test.editor": "Saved name"])
        draft.merge(installed + installed)
        precondition(draft.rows(query: "", selectedOnly: false).count == 3)
        precondition(draft.rows(query: "EDITOR", selectedOnly: true).first?.name == "Saved name")
        precondition(draft.rows(query: "off", selectedOnly: true).count == 1)
        precondition(draft.rows(query: "", selectedOnly: true, category: .development).first?.id == "test.editor")
        precondition(WorkAppCategory.classify(id: "com.tinyspeck.slackmacgap", name: "Slack",
                                              metadata: "public.app-category.business") == .social)
        precondition(WorkAppCategory.classify(id: "com.apple.Terminal", name: "터미널",
                                              metadata: "public.app-category.utilities") == .development)
        precondition(WorkAppCategory.classify(id: "example", name: "카카오톡", metadata: nil) == .social)
        precondition(WorkAppCategory.classify(id: "example", name: "Cursor Helper", metadata: nil) == .other)
        precondition(WorkAppCategory.classify(id: "example", name: "Puzzle",
                                              metadata: "public.app-category.puzzle-games") == .games)
        precondition(WorkAppCategory.classify(id: "com.openai.codex", name: "ChatGPT",
                                              metadata: "public.app-category.developer-tools") == .ai)
        precondition(WorkAppCategory.classify(id: "com.openai.codex", name: "Codex", metadata: nil) == .development)
        let absent = draft.rows(query: "Offline", selectedOnly: true).first!
        precondition(absent.icon(size: 26).tiffRepresentation != nil)
        draft.merge(installed, select: true)
        precondition(draft.selected.count == 3)
        precondition(AppLanguage(defaults: prefs) == .system)
        precondition(MiniTimerMode(defaults: prefs) == .elapsed)
        prefs.set("unknown-mode", forKey: MiniTimerMode.key)
        precondition(MiniTimerMode(defaults: prefs) == .elapsed)
        prefs.removeObject(forKey: MiniTimerMode.key)

        var time = 1.0
        var idle = 0.0
        let feed = ActivitySource(frontApp: { "test.editor" }, now: { time }, idle: { idle },
                                  bannerIDs: { nil }, screenLocked: { false })
        let delegate = TeumApp(defaults: prefs, activity: feed, discoverApps: {
            installed.map { WorkApp(id: $0.id, name: $0.name, url: nil, category: $0.category) } + ["Slack", "Figma", "Discord", "Gmail", "Spotify", "ChatGPT", "Safari", "Terminal"].map {
                WorkApp(id: "test." + $0, name: $0, url: nil)
            }
        })
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        precondition(delegate.session.phase == .outside && delegate.settings?.isVisible == true)
        func control<T: NSView>(_ type: T.Type) -> T {
            delegate.settings!.contentView!.subviews.compactMap { $0 as? T }.first!
        }
        func button(_ title: String) -> NSButton {
            delegate.settings!.contentView!.subviews.compactMap { $0 as? NSButton }.first { $0.title == title }!
        }
        func waitForApps() -> NSTableView {
            let table = control(NSScrollView.self).documentView as! NSTableView
            let deadline = Date(timeIntervalSinceNow: 3)
            while table.numberOfRows < 17 && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            precondition(table.numberOfRows == 17)
            return table
        }
        func search(_ query: String) {
            control(NSSearchField.self).stringValue = query
            delegate.settings!.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        }
        func changeLanguage(_ name: String) {
            let picker = control(NSPopUpButton.self)
            picker.selectItem(withTitle: name)
            precondition(picker.sendAction(picker.action, to: picker.target))
        }
        func changeMode(_ mode: MiniTimerMode, example: String) {
            let picker = control(NSSegmentedControl.self)
            picker.selectedSegment = MiniTimerMode.allCases.firstIndex(of: mode)!
            precondition(picker.sendAction(picker.action, to: picker.target))
            precondition(picker.accessibilityHelp()?.hasSuffix(example) == true)
            let label = delegate.settings!.contentView!.subviews.compactMap { $0 as? NSTextField }
                .first { $0.stringValue.hasSuffix(example) }!
            precondition(label.intrinsicContentSize.width <= label.bounds.width)
        }
        func select(_ title: String) {
            delegate.menuNeedsUpdate(delegate.menu)
            let item = delegate.menu.item(withTitle: title)!
            precondition(NSApp.sendAction(item.action!, to: item.target, from: item))
        }
        func snapshot(_ name: String, dark: Bool) throws {
            let window = delegate.settings!
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = window.contentView!
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            window.displayIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            // The native titlebar and window material are outside the content view.
            window.effectiveAppearance.performAsCurrentDrawingAppearance {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                NSColor.windowBackgroundColor.setFill()
                view.bounds.fill(using: .destinationOver)
                NSGraphicsContext.restoreGraphicsState()
            }
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/\(name).png"))
        }

        let table = waitForApps()
        changeLanguage("English")
        precondition(control(NSSegmentedControl.self).selectedSegment == 0)
        precondition(control(NSSegmentedControl.self).label(forSegment: 0) == "Elapsed time")
        changeMode(.current, example: "07:00")
        changeMode(.elapsed, example: "67:00")
        precondition(!button("Get Started").isEnabled)
        try snapshot("setup", dark: false)
        func rowButton(_ index: Int) -> NSButton {
            let row = table.view(atColumn: 0, row: index, makeIfNecessary: true)!
            return row.subviews.compactMap { $0 as? NSButton }.first!
        }
        func toggleMatch(_ query: String) {
            search(query)
            precondition(table.numberOfRows == 2)
            rowButton(1).performClick(nil)
        }
        button("Development").performClick(nil)
        precondition(table.numberOfRows == 3 && rowButton(0).title == "Select All")
        rowButton(0).performClick(nil)
        precondition(rowButton(1).state == .on && rowButton(2).state == .on)
        precondition(rowButton(0).title == "Deselect All")
        changeLanguage("한국어")
        precondition(control(NSSegmentedControl.self).label(forSegment: 1) == "누적 사용 시간")
        precondition(prefs.object(forKey: MiniTimerMode.key) == nil)
        precondition(table.numberOfRows == 3 && rowButton(0).title == "모두 해제")
        rowButton(0).performClick(nil)
        button("소셜 · 메신저").performClick(nil)
        search("slack")
        rowButton(0).performClick(nil)
        search("")
        precondition(table.numberOfRows == 3 && rowButton(1).state == .off && rowButton(2).state == .on)
        rowButton(2).performClick(nil)
        button("전체 앱").performClick(nil)
        toggleMatch("edi")
        toggleMatch("test.notes")
        search("")
        button("선택됨").performClick(nil)
        precondition(table.numberOfRows == 4)
        precondition(prefs.object(forKey: "apps") == nil && prefs.object(forKey: "language") == nil)
        try snapshot("setup-ko", dark: true)
        button("시작하기").performClick(nil)
        precondition(delegate.settings == nil && delegate.session.phase == .measuring)
        precondition(AppLanguage(defaults: prefs) == .korean && durationText(3660) == "1시간 1분")
        precondition(prefs.dictionary(forKey: "apps") as? [String: String] == ["test.editor": "Editor", "test.notes": "Notes"])
        select("알림 미리 보기")
        let reminder = app.windows.compactMap { $0.contentView as? ReminderView }.first!
        let fields = reminder.subviews.compactMap { $0 as? NSTextField }
        precondition(fields.contains { $0.stringValue == "벌써 45분이네" })
        precondition(fields.contains { $0.stringValue.hasPrefix("미리 보기 ·") && $0.stringValue.contains("10분 연장") })
        precondition(fields.allSatisfy { $0.intrinsicContentSize.width <= $0.bounds.width })
        select("업무 리포트…")
        precondition(delegate.workReport?.title == "Teum · 업무 리포트")
        select("설정…")
        _ = waitForApps()
        precondition(button("선택됨").accessibilityLabel() == "선택됨, 2")
        changeMode(.desk, example: "57:00")
        changeLanguage("English")
        precondition(control(NSSegmentedControl.self).selectedSegment == 1)
        button("Cancel").performClick(nil)
        precondition(AppLanguage.current == .korean && delegate.settings == nil)
        precondition(MiniTimerMode(defaults: prefs) == .elapsed)
        select("설정…")
        changeLanguage("English")
        button("Save").performClick(nil)
        precondition(delegate.workReport?.title == "Teum · Work Report")
        precondition(AppLanguage(defaults: prefs) == .english && delegate.session.phase == .measuring)
        delegate.workReport?.close()
        // A single history must survive repeated preference changes, including
        // a return after a ten-minute automatic break.
        func advance(_ seconds: Double, gap: Double = 0) {
            time += seconds
            idle = gap
            delegate.menuNeedsUpdate(delegate.menu)
        }
        for _ in 0..<5 { advance(60) }
        advance(300, gap: 300)
        advance(300)
        for _ in 0..<7 { advance(60) }
        let progress = delegate.mini.clock.readout?.fraction
        let work = delegate.work.today.total
        precondition(progress == 420.0 / 2700 && delegate.mini.clock.readout?.text == "22:00")
        for (mode, example, expected) in [(MiniTimerMode.desk, "57:00", "12:00"),
                                          (.current, "07:00", "07:00"), (.elapsed, "67:00", "22:00")] {
            select("Settings…")
            let saved = MiniTimerMode(defaults: prefs)
            precondition(control(NSSegmentedControl.self).selectedSegment == MiniTimerMode.allCases.firstIndex(of: saved))
            changeMode(mode, example: example)
            precondition(MiniTimerMode(defaults: prefs) == saved)
            button("Save").performClick(nil)
            precondition(MiniTimerMode(defaults: prefs) == mode && delegate.settings == nil)
            precondition(delegate.mini.clock.readout?.text == expected && delegate.mini.clock.readout?.fraction == progress)
            precondition(delegate.session.elapsed == 420 && delegate.session.reminderAt == 2700)
            precondition(delegate.work.today.total == work)
        }
        print("Settings checks passed: onboarding, app selection, languages, cancel, save and live mini timer modes")
    }
}
