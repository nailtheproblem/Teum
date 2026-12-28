import Foundation

/// Completed reports have independent files. Looking up the dates in a month
/// never decodes a report, and normal activity checks perform no history I/O.
final class WorkHistory {
    typealias Day = WorkLedger.Day
    private let directory: URL
    private var calendar: Calendar
    private var unsaved: [String: Day] = [:]
    private(set) var readFailed = false
    var hasUnsavedDays: Bool { !unsaved.isEmpty }

    init(directory: URL, calendar: Calendar = .autoupdatingCurrent) {
        self.directory = directory
        self.calendar = Calendar(identifier: .gregorian)
        self.calendar.timeZone = calendar.timeZone
    }

    static func local() -> WorkHistory {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return WorkHistory(directory: support.appendingPathComponent("Teum/WorkHistory", isDirectory: true))
    }

    private func key(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d.json", parts.year!, parts.month!, parts.day!)
    }

    // A rollover can finish before the preferences checkpoint is replaced.
    // After a clock rewind the longer record can have an earlier end date.
    func preferredArchive(over checkpoint: Day) -> Day? {
        guard checkpoint.hasActivity, let existing = load(checkpoint.start) else { return nil }
        func duration(_ day: Day) -> TimeInterval {
            day.hours.values.reduce(day.total) { $0 + $1.rest }
        }
        let difference = duration(existing) - duration(checkpoint)
        // At equal coverage prefer a confirmed break over provisional work.
        if difference > 0.000_001 || (abs(difference) <= 0.000_001 && existing.total <= checkpoint.total) {
            return existing
        }
        return nil
    }

    func recover(_ checkpoint: Day) {
        if preferredArchive(over: checkpoint) == nil { save(checkpoint) }
    }

    func save(_ day: Day) {
        guard day.hasActivity else { return }
        let name = key(day.start)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(day).write(to: directory.appendingPathComponent(name), options: .atomic)
            unsaved.removeValue(forKey: name)
        } catch {
            // Keep a failed write available to the report and retry at checkpoints.
            unsaved[name] = day
        }
    }

    func retryWrites() {
        for day in unsaved.values { save(day) }
    }

    func load(_ date: Date) -> Day? {
        readFailed = false
        let name = key(date)
        if let day = unsaved[name] { return day }
        do {
            let data = try Data(contentsOf: directory.appendingPathComponent(name))
            let day = try JSONDecoder().decode(Day.self, from: data)
            guard key(day.start) == name else { readFailed = true; return nil }
            return day
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            readFailed = true
            return nil
        }
    }

    private func files() throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: directory.path).filter {
                $0.range(of: #"^\d{4}-\d{2}-\d{2}\.json$"#, options: .regularExpression) != nil
            }
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    var hasDays: Bool { !unsaved.isEmpty || (try? files().isEmpty) != true }

    func recordedDates(in dates: [Date]) -> Set<Date> {
        var saved = Set<Date>()
        for date in dates {
            let name = key(date)
            if unsaved[name] != nil || FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path) {
                saved.insert(date)
            }
        }
        return saved
    }

    // A clock adjustment can bring an already archived date back to today.
    func clear(day: Date) throws {
        let name = key(day)
        do { try FileManager.default.removeItem(at: directory.appendingPathComponent(name)) }
        catch CocoaError.fileNoSuchFile { }
        unsaved.removeValue(forKey: name)
    }

    func clear() throws {
        for name in try files() { try FileManager.default.removeItem(at: directory.appendingPathComponent(name)) }
        unsaved.removeAll()
        readFailed = false
    }
}
