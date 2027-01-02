import Foundation

enum MiniTimerMode: String, CaseIterable {
    case elapsed, desk, current

    static let key = "miniTimerMode"

    init(defaults: UserDefaults) {
        self = defaults.string(forKey: Self.key).flatMap(Self.init(rawValue:)) ?? .elapsed
    }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .elapsed: return language.text("Elapsed time", "전체 경과 시간")
        case .desk: return language.text("Total desk time", "누적 사용 시간")
        case .current: return language.text("Since last break", "휴식 후 사용 시간")
        }
    }
}

/// A rolling hour for the floating clock. Only state changes are kept, never
/// app names or individual inputs. The movement clock owns all deadlines.
struct TimerHistory {
    static let window: TimeInterval = 3600
    enum Kind { case desk, idle, rest, inactive }

    struct Arc: Equatable {
        let kind: Kind
        let start, end: Double   // Fractions of a turn clockwise from noon.
    }

    struct Ring: Equatable {
        var arcs: [Arc] = []
        var desk: TimeInterval = 0
        var rest: TimeInterval = 0
        var idle: TimeInterval = 0
    }

    // A new change inherits the totals at its start. This keeps the digits
    // independent of ring eviction and makes backdated confirmation reversible.
    private struct Totals {
        var desk: TimeInterval
        var rest: TimeInterval = 0
    }
    private struct Change {
        let start: TimeInterval
        let kind: Kind
        let before: Totals
    }
    private var changes: [Change] = []
    private let initial: Totals
    private var lastObservation: TimeInterval?
    private var manualEnd: TimeInterval?
    private var availableSince: TimeInterval = 0
    private var wasBlocked = false
    var automaticRest: Bool { changes.last?.kind == .rest && manualEnd == nil }

    init(carriedDesk: TimeInterval = 0) {
        initial = Totals(desk: carriedDesk)
        if carriedDesk > 0 { mark(.desk, at: 0) }
    }

    private func totals(at time: TimeInterval) -> Totals {
        guard let last = changes.last else { return initial }
        var total = last.before
        let duration = max(0, time - last.start)
        switch last.kind {
        case .desk, .idle: total.desk += duration
        case .rest: total.rest += duration
        case .inactive: break
        }
        return total
    }

    func reading(_ mode: MiniTimerMode, session: FocusSession, at now: TimeInterval) -> TimeInterval {
        switch mode {
        case .elapsed:
            let total = totals(at: now)
            return total.desk + total.rest
        case .desk: return totals(at: now).desk
        case .current:
            let extra = session.phase == .measuring ? max(0, now - session.time) : 0
            return session.elapsed + extra
        }
    }

    mutating func record(_ session: FocusSession, inputAt: TimeInterval?, blocked: Bool) {
        let now = session.time
        let previous = lastObservation ?? now
        guard now >= previous else { return }
        defer {
            lastObservation = now
            wasBlocked = blocked
            manualEnd = session.restEnd
            trim(at: now)
        }

        // A manual break may finish between two checks, or be ended early.
        if let end = manualEnd, session.restEnd == nil {
            let finished = min(end, now)
            mark(.inactive, at: finished)
            availableSince = max(availableSince, finished)
        }
        if wasBlocked { availableSince = now }
        if let start = session.lockBreakStart, wasBlocked {
            mark(.rest, at: start)
            mark(.inactive, at: now)
        }
        // A lock can be the first observation at the five-minute deadline.
        // Confirm the unlocked part before closing it. Never backdate on wake.
        if let start = session.automaticRestStart, start >= availableSince, !wasBlocked {
            mark(.rest, at: start)
        }
        if blocked || session.paused {
            mark(.inactive, at: now)
            availableSince = now
            return
        }
        if session.restEnd != nil {
            mark(.rest, at: now)
            return
        }

        // The same late sample may also contain the return.
        if let input = session.lastInput {
            let since = max(availableSince, input)
            mark(now - since >= session.idleLimit ? .idle : .desk, at: since)
        } else if changes.last?.kind == .rest {
            if let inputAt, inputAt.isFinite, inputAt > previous, inputAt <= now {
                mark(.inactive, at: inputAt)
            } else if session.phase == .outside {
                mark(.inactive, at: now)
            }
        } else {
            mark(.inactive, at: now)
        }
    }

    private mutating func mark(_ kind: Kind, at start: TimeInterval) {
        guard changes.last?.kind != kind else { return }
        while let last = changes.last, last.start >= start { changes.removeLast() }
        guard changes.last?.kind != kind, !changes.isEmpty || kind != .inactive else { return }
        changes.append(Change(start: start, kind: kind, before: totals(at: start)))
    }

    private mutating func trim(at now: TimeInterval) {
        let cutoff = now - Self.window
        // The first change still describes the start of the visible hour.
        var drop = max(0, changes.count - 256)
        while drop + 1 < changes.count && changes[drop + 1].start <= cutoff { drop += 1 }
        if drop > 0 { changes.removeFirst(drop) }
    }

    func ring(at now: TimeInterval) -> Ring {
        var result = Ring()
        guard let first = changes.first else { return result }
        let origin = max(first.start, now - Self.window)
        for i in changes.indices {
            let change = changes[i]
            guard change.kind != .inactive else { continue }
            let start = max(change.start, origin)
            let end = i + 1 < changes.count ? min(changes[i + 1].start, now) : now
            guard end > start else { continue }
            if change.kind == .desk { result.desk += end - start }
            if change.kind == .rest { result.rest += end - start }
            if change.kind == .idle { result.idle += end - start }
            result.arcs.append(Arc(kind: change.kind, start: (start - origin) / Self.window,
                                   end: (end - origin) / Self.window))
        }
        return result
    }
}
