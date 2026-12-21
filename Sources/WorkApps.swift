import AppKit
import UniformTypeIdentifiers

struct WorkApp {
    let id: String
    let name: String
    let url: URL?
    let category: WorkAppCategory

    init(id: String, name: String, url: URL?, category: WorkAppCategory? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.category = category ?? .classify(id: id, name: name, metadata: nil)
    }

    func icon(size: CGFloat) -> NSImage {
        let workspace = NSWorkspace.shared
        let dimensions = NSSize(width: size, height: size)
        if let source = url ?? workspace.urlForApplication(withBundleIdentifier: id),
           FileManager.default.fileExists(atPath: source.path),
           let icon = workspace.icon(forFile: source.path).copy() as? NSImage, icon.isValid {
            icon.size = dimensions
            return icon
        }

        // A saved app may be on an unmounted drive. Keep it identifiable and removable.
        let initial = String(name.prefix(1)).uppercased() as NSString
        return NSImage(size: dimensions, flipped: false) { rect in
            let tile = rect.insetBy(dx: size * 0.08, dy: size * 0.08)
            NSColor(srgbRed: 0.17, green: 0.44, blue: 0.42, alpha: 1).setFill()
            NSBezierPath(roundedRect: tile, xRadius: size * 0.2, yRadius: size * 0.2).fill()
            let style: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size * 0.5, weight: .semibold), .foregroundColor: NSColor.white
            ]
            let bounds = initial.size(withAttributes: style)
            initial.draw(at: NSPoint(x: (size - bounds.width) / 2, y: (size - bounds.height) / 2), withAttributes: style)
            return true
        }
    }

    static func read(_ url: URL, includeAgents: Bool = false) -> WorkApp? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
              !id.isEmpty, id != Bundle.main.bundleIdentifier else { return nil }
        if !includeAgents {
            for key in ["LSBackgroundOnly", "LSUIElement"] {
                if let flag = bundle.infoDictionary?[key], (String(describing: flag) as NSString).boolValue {
                    return nil
                }
            }
        }
        let display = FileManager.default.displayName(atPath: url.path)
        let name = display.lowercased().hasSuffix(".app") ? String(display.dropLast(4)) : display
        let metadata = bundle.infoDictionary?["LSApplicationCategoryType"] as? String
        return WorkApp(id: id, name: name, url: url,
                       category: .classify(id: id, name: name, metadata: metadata))
    }

    static func installed(in folders: [URL] = FileManager.default.urls(
        for: .applicationDirectory, in: [.userDomainMask, .localDomainMask, .systemDomainMask]
    )) -> [WorkApp] {
        var result: [WorkApp] = []
        for folder in folders {
            guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in files where url.pathExtension.lowercased() == "app" {
                files.skipDescendants()
                if let app = read(url.resolvingSymlinksInPath()) { result.append(app) }
            }
        }
        return result
    }

    static func running() -> [WorkApp] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  let name = app.localizedName, id != Bundle.main.bundleIdentifier else { return nil }
            return WorkApp(id: id, name: name, url: app.bundleURL)
        }
    }

    static func choose(language: AppLanguage) -> [WorkApp] {
        let chooser = NSOpenPanel()
        chooser.allowedContentTypes = [.applicationBundle]
        chooser.allowsMultipleSelection = true
        chooser.canChooseDirectories = false
        chooser.directoryURL = URL(fileURLWithPath: "/Applications")
        chooser.prompt = language.text("Add", "추가")
        chooser.title = language.text("Select Work Apps", "업무 앱 선택")
        NSApp.activate(ignoringOtherApps: true)
        guard chooser.runModal() == .OK else { return [] }
        return chooser.urls.compactMap { read($0, includeAgents: true) }
    }
}

/// An edit stays local to the window until Save. Only selected IDs and names are persisted.
struct WorkAppSelection {
    private var catalog: [String: WorkApp] = [:]
    private(set) var selected: [String: String]

    init(selected: [String: String]) {
        self.selected = selected
        for (id, name) in selected {
            catalog[id] = WorkApp(id: id, name: name, url: nil)
        }
    }

    mutating func merge(_ apps: [WorkApp], select: Bool = false) {
        for app in apps {
            // Preserve the label already used for today's per-app totals.
            let existing = catalog[app.id]
            let name = existing?.name ?? app.name
            let category = app.category == .other ? existing?.category : app.category
            catalog[app.id] = WorkApp(id: app.id, name: name, url: existing?.url ?? app.url, category: category)
            if select { selected[app.id] = name }
        }
    }

    mutating func toggle(_ app: WorkApp) {
        selected[app.id] = selected[app.id] == nil ? app.name : nil
    }

    var counts: [WorkAppCategory: Int] {
        Dictionary(grouping: catalog.values, by: \.category).mapValues(\.count)
    }

    mutating func setSelected(_ value: Bool, for apps: [WorkApp]) {
        for app in apps { selected[app.id] = value ? app.name : nil }
    }

    func rows(query: String, selectedOnly: Bool, category: WorkAppCategory? = nil) -> [WorkApp] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.values.filter {
            (category == nil || category == $0.category) &&
                (!selectedOnly || selected[$0.id] != nil) &&
                (search.isEmpty || $0.name.localizedStandardContains(search) || $0.id.localizedStandardContains(search))
        }.sorted {
            $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
