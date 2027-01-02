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

/// Only the open interval can be revised when an idle gap becomes a break.
/// Settled totals stay independent of report tracking and reminder deadlines.
struct TimerHistory {
    private enum Kind { case desk, rest, inactive }
    private struct Totals {
        var desk: TimeInterval
        var rest: TimeInterval = 0
    }
    private var settled: Totals
    private var kind: Kind
    private var startedAt: TimeInterval = 0
    private var lastObservation: TimeInterval?
    private var manualEnd: TimeInterval?
    private var availableSince: TimeInterval = 0
    private var wasBlocked = false
    var automaticRest: Bool { kind == .rest && manualEnd == nil }

    init(carriedDesk: TimeInterval = 0) {
        settled = Totals(desk: carriedDesk)
        kind = carriedDesk > 0 ? .desk : .inactive
    }

    private func totals(at time: TimeInterval) -> Totals {
        var total = settled
        let duration = max(0, time - startedAt)
        switch kind {
        case .desk: total.desk += duration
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
            mark(.desk, at: max(availableSince, input))
        } else if kind == .rest {
            if let inputAt, inputAt.isFinite, inputAt > previous, inputAt <= now {
                mark(.inactive, at: inputAt)
            } else if session.phase == .outside {
                mark(.inactive, at: now)
            }
        } else {
            mark(.inactive, at: now)
        }
    }

    private mutating func mark(_ next: Kind, at start: TimeInterval) {
        guard kind != next else { return }
        // Settle at the event boundary, even when the sample confirming it
        // arrives later. Short input gaps stay in the open desk interval.
        settled = totals(at: start)
        kind = next
        startedAt = start
    }
}
