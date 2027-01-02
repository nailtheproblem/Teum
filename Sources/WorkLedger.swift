import Foundation

/// One local day. App switches only change totals, never the number of spans.
struct WorkLedger {
    /// One sparse aggregate per clock hour. No added list of app switches.
    struct Hour: Codable, Equatable {
        var apps: [String: TimeInterval] = [:]
        var tasks: [String: TimeInterval] = [:]
        var rest: TimeInterval = 0
        // Older spans have a task and a time range, but no app attribution.
        var unattributed: TimeInterval = 0
        var work: TimeInterval { apps.values.reduce(unattributed, +) }
        var unassigned: TimeInterval { max(0, work - tasks.values.reduce(0, +)) }
    }

    struct Span: Codable, Equatable {
        enum Kind: String, Codable { case work, manual, automatic }
        let kind: Kind
        let start: Date
        var end: Date
        var seconds: TimeInterval
        let task: String?
        // Optional so old checkpoints and clients keep the automatic break kind.
        var screenLock: Bool?
    }

    struct Day: Codable, Equatable {
        let start: Date
        var apps: [String: TimeInterval] = [:]
        var tasks: [String: TimeInterval] = [:]
        var task: String?
        // Older checkpoints contain totals but no chronology.
        private var history: [Span]?
        private var buckets: [Int: Hour]?
        var spans: [Span] { history ?? [] }
        var hasActivity: Bool { !apps.isEmpty || !spans.isEmpty || buckets?.isEmpty == false }
        var total: TimeInterval { apps.values.reduce(0, +) }
        var unassigned: TimeInterval { max(0, total - tasks.values.reduce(0, +)) }

        init(start: Date) { self.start = start }

        // Resolve a 1.6 checkpoint lazily. A merged span can contain gaps.
        // Only assign it if its hour is certain or all of its time was counted.
        var hours: [Int: Hour] {
            if let buckets { return buckets }
            var result: [Int: Hour] = [:]
            for span in spans {
                let offset = span.start.timeIntervalSince(start)
                let length = span.end.timeIntervalSince(span.start)
                // Wall time and elapsed time use separate clocks. A small drift
                // (or a shorter wall interval) is not a break in activity.
                if span.kind == .work, length - span.seconds >= 1,
                   offset + length > (floor(offset / 3600) + 1) * 3600 { continue }
                Self.split(span, offset: offset, app: nil, into: &result)
            }
            return result
        }

        private static func split(_ span: Span, offset: TimeInterval, app: String?,
                                  into hours: inout [Int: Hour]) {
            // Use elapsed hour indices so repeated hours on a fall-back day
            // stay distinct. Most calls only touch one existing dictionary.
            var position = max(0, offset)
            let end = min(25 * 3600, offset + span.seconds)
            while position < end {
                let hour = Int(position / 3600)
                let next = min(end, Double((hour + 1) * 3600))
                let amount = next - position
                if span.kind == .work {
                    if let app { hours[hour, default: Hour()].apps[app, default: 0] += amount }
                    else { hours[hour, default: Hour()].unattributed += amount }
                    if let task = span.task { hours[hour, default: Hour()].tasks[task, default: 0] += amount }
                } else {
                    hours[hour, default: Hour()].rest += amount
                }
                position = next
            }
        }

        mutating func append(_ span: Span, continuing: Bool, app: String? = nil) {
            if buckets == nil { buckets = hours }
            Self.split(span, offset: span.start.timeIntervalSince(start), app: app, into: &buckets!)
            if continuing, let index = history?.indices.last, let last = history?[index],
               last.kind == span.kind, last.screenLock == span.screenLock,
               last.task == span.task, span.end >= last.end {
                history?[index].end = span.end
                history?[index].seconds += span.seconds
            } else {
                if history == nil { history = [] }
                if history?.count == 192 { history?.removeFirst() }
                history?.append(span)
            }
        }
    }

    private(set) var today: Day
    private var active: (app: String, start: TimeInterval, cutoff: TimeInterval)?
    private var nextDay: Date
    // Freeze the monotonic split once made. A wall-clock correction during
    // a pending break must not move seconds from one report to the other.
    private var dayBoundary: TimeInterval = 0
    private var lastSave: TimeInterval = 0
    private var dirty = false
    private let calendar: Calendar
    private var previous: TimeInterval?
    private var previousDate: Date?
    private var manualEnd: TimeInterval?
    private(set) var automaticRest = false
    private var canJoin = false
    private var earliest: TimeInterval = 0
    // Reading time is provisional until another input or a full idle break.
    // This copy-on-write snapshot is never written to disk.
    private var provisional: (input: TimeInterval, day: Day)?
    private let history: WorkHistory?
    // Usually just yesterday. A clock adjustment can revisit the same day
    // while the five-minute gap is still provisional.
    private var pendingBreak: (input: TimeInterval, days: [Date: Day])?
    private var wasBlocked = false
    private var lastApp: String?
    private var generation: UInt64?

    init(data: Data? = nil, date: Date = Date(), calendar: Calendar = .autoupdatingCurrent,
         history: WorkHistory? = nil) {
        self.history = history
        self.calendar = calendar
        let start = calendar.startOfDay(for: date)
        let saved = data.flatMap { try? JSONDecoder().decode(Day.self, from: $0) }
        if let saved, saved.start != start {
            history?.recover(saved)
            today = history?.load(start) ?? Day(start: start)
            today.task = nil
        } else if let saved, let archived = history?.preferredArchive(over: saved) {
            // Restore the more complete report without changing the user's selection.
            today = archived
            today.task = saved.task
        } else {
            today = saved ?? Day(start: start)
        }
        nextDay = calendar.date(byAdding: .day, value: 1, to: start)!
        dirty = data != nil && today != saved
    }

    /// Settle the preceding slice on the existing activation / idle checks.
    /// The movement clock is independent of the report.
    mutating func record(_ session: FocusSession, date: Date, app: String?,
                         blocked: Bool = false, inputAt: TimeInterval? = nil) {
        let now = session.time
        guard now >= (previous ?? 0) else { return }
        if previous == nil { earliest = now }
        let confirmed = wasBlocked ? nil : session.automaticRestStart
        if let pending = pendingBreak {
            if confirmed == pending.input {
                for day in pending.days.values {
                    if day.start == today.start { provisional = (pending.input, day) }
                    else { history?.save(day) }
                }
            }
            if session.pendingRestStart != pending.input || confirmed != nil || blocked { pendingBreak = nil }
        }
        if date >= nextDay || date < today.start {
            let target = calendar.startOfDay(for: date)
            let prior = previous ?? now
            repeat {
                let boundary = date >= nextDay ? max(prior, now - date.timeIntervalSince(nextDay)) : prior
                let end = boundary > prior ? nextDay : previousDate ?? nextDay
                if previous != nil, boundary > prior || confirmed != nil {
                    settle(session, date: end.addingTimeInterval(now - boundary), app: app, blocked: blocked,
                           inputAt: inputAt, confirmed: confirmed, until: boundary)
                }
                if !blocked && !wasBlocked { rememberGap(session, until: boundary, end: end) }
                history?.save(today)
                // Only an open break can span a full intervening day.
                // Skip unobserved days on sleep or a calendar jump.
                let start = boundary > prior && automaticRest ? nextDay : target
                today = history?.load(start) ?? Day(start: start)
                today.task = nil
                dayBoundary = boundary
                nextDay = calendar.date(byAdding: .day, value: 1, to: start)!
                provisional = nil
                canJoin = false
            } while date >= nextDay
            dirty = true
        }
        settle(session, date: date, app: app, blocked: blocked, inputAt: inputAt,
               confirmed: confirmed, until: now)
        lastApp = app
        active = nil
        if let app, !blocked, let cutoff = session.workCutoff, cutoff > now {
            active = (app, now, cutoff)
        }
        manualEnd = session.restEnd
        previous = now
        previousDate = date
        wasBlocked = blocked
        if blocked || session.paused || (!session.started && manualEnd == nil && !automaticRest) {
            separate(at: now)
        }
    }

    private mutating func rememberGap(_ session: FocusSession, until boundary: TimeInterval, end: Date) {
        guard let input = session.pendingRestStart, input >= earliest, input < boundary,
              boundary - input < FocusSession.restLength else { return }
        let seconds = boundary - max(input, dayBoundary)
        guard seconds > 0 else { return }
        if pendingBreak == nil { pendingBreak = (input, [:]) }
        var corrected = pendingBreak?.days[today.start] ?? provisional?.day ?? today
        corrected.append(Span(kind: .automatic, start: max(today.start, end.addingTimeInterval(-seconds)),
                              end: end, seconds: seconds, task: nil), continuing: false)
        pendingBreak?.days[today.start] = corrected
    }

    private mutating func settle(_ session: FocusSession, date: Date, app: String?, blocked: Bool,
                                 inputAt: TimeInterval?, confirmed: TimeInterval?, until: TimeInterval) {
        let now = session.time
        let observedFrom = previous ?? now
        let prior = max(observedFrom, dayBoundary)
        let input = confirmed ?? session.lastInput
        if let snapshot = provisional, confirmed == snapshot.input {
            let task = today.task
            today = snapshot.day
            today.task = task
            dirty = true
        }
        if provisional?.input != input || confirmed != nil { provisional = nil }

        if let active {
            let start = max(active.start, dayBoundary)
            let end = min(until, active.cutoff, confirmed ?? now)
            // Split only the part after the last real input. A five-minute
            // break can then reclaim this time without double counting it.
            if let input, confirmed == nil, end > max(start, input), provisional == nil {
                credit(active.app, start, input, now, date)
                provisional = (input, today)
                credit(active.app, max(start, input), end, now, date)
            } else {
                credit(active.app, start, end, now, date)
            }
        }
        if let manualEnd, !wasBlocked {
            append(.manual, prior, min(manualEnd, until), now, date)
        }
        if let start = session.lockBreakStart, wasBlocked {
            append(.automatic, max(prior, start), until, now, date, screenLock: true)
        }
        if generation != session.generation && confirmed == nil {
            separate(at: now)
        }
        generation = session.generation
        if let confirmed, confirmed >= earliest {
            automaticRest = true
        }
        if automaticRest {
            let start = max(confirmed ?? prior, dayBoundary, earliest)
            let returned = session.lastInput ?? inputAt.flatMap { $0 > observedFrom && $0 <= now ? $0 : nil }
            append(.automatic, start, min(until, returned ?? until), now, date)
            // Both sides of midnight need the same return timestamp.
            if until == now, returned != nil || app == nil || session.restEnd != nil { automaticRest = false }
        }

        // A return can fall between two idle checks. Credit only time after
        // the actual input, and only if the same work app stayed in front.
        if let app, lastApp == app, !blocked, !wasBlocked, let input = session.lastInput,
           input > observedFrom, input < until, let cutoff = session.workCutoff {
            let start = max(prior, input, active?.cutoff ?? prior)
            let end = min(until, cutoff)
            if end > start {
                if provisional == nil { provisional = (input, today) }
                credit(app, start, end, now, date)
            }
        }
    }

    mutating func clearHistory() throws {
        try history?.clear()
        pendingBreak = nil
    }

    private mutating func separate(at time: TimeInterval) {
        earliest = time
        canJoin = false
        provisional = nil
        automaticRest = false
    }

    private mutating func credit(_ app: String, _ start: TimeInterval, _ end: TimeInterval,
                                 _ now: TimeInterval, _ date: Date) {
        guard end > start else { return }
        today.apps[app, default: 0] += end - start
        if let task = today.task { today.tasks[task, default: 0] += end - start }
        append(.work, start, end, now, date, app: app)
    }

    private mutating func append(_ kind: Span.Kind, _ start: TimeInterval, _ end: TimeInterval,
                                 _ now: TimeInterval, _ date: Date, app: String? = nil, screenLock: Bool? = nil) {
        guard end > start else { return }
        let wallStart = max(today.start, date.addingTimeInterval(start - now))
        today.append(Span(kind: kind, start: wallStart,
                          end: max(wallStart, date.addingTimeInterval(end - now)), seconds: end - start,
                          task: kind == .work ? today.task : nil, screenLock: screenLock), continuing: canJoin, app: app)
        canJoin = true
        dirty = true
    }

    mutating func choose(_ name: String?) {
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        today.task = clean.flatMap { $0.isEmpty ? nil : String($0.prefix(50)) }
        dirty = true
    }

    mutating func clear() throws {
        try history?.clear(day: today.start)
        pendingBreak?.days.removeValue(forKey: today.start)
        today = Day(start: today.start)
        separate(at: previous ?? 0)
        dirty = true
    }

    mutating func checkpoint(at now: TimeInterval, force: Bool = false) -> Data? {
        guard dirty, force || now - lastSave >= 300, let data = try? JSONEncoder().encode(today) else { return nil }
        dirty = false
        lastSave = now
        return data
    }

    static func ranked(_ totals: [String: TimeInterval]) -> [(key: String, value: TimeInterval)] {
        totals.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            return a.key.localizedStandardCompare(b.key) == .orderedAscending
        }
    }
}
