import Foundation

/// A display-only projection between the session's next two activity checks.
struct TimerReadout: Equatable {
    let phase: FocusSession.Phase
    let mode: MiniTimerMode
    let seconds: Int
    // The two clocks can display different digits but share one deadline.
    private let progressSeconds: Int
    let total: Int

    init(_ session: FocusSession, at now: TimeInterval) {
        self.init(session, at: now, history: TimerHistory(), mode: .current)
    }

    init(_ session: FocusSession, at now: TimeInterval, history: TimerHistory, mode: MiniTimerMode) {
        self.mode = mode
        if let end = session.countdownEnd {
            phase = .resting
            seconds = Int(ceil(max(0, end - now)))
            total = Int(FocusSession.restLength)
            progressSeconds = total - seconds
        } else {
            phase = session.phase
            progressSeconds = Int(history.reading(.current, session: session, at: now) + 0.000_001)
            seconds = mode == .current ? progressSeconds : Int(history.reading(mode, session: session, at: now) + 0.000_001)
            total = Int(ceil(session.reminderAt))
        }
    }

    private func clock(_ value: Int) -> String { String(format: "%02d:%02d", value / 60, value % 60) }
    var text: String { clock(seconds) }
    var progressText: String { clock(progressSeconds) + " / " + clock(total) }
    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(progressSeconds) / Double(total)))
    }

    // Align to the actual second boundary, including after app switches.
    static func nextChange(_ session: FocusSession, at now: TimeInterval,
                           history: TimerHistory, mode: MiniTimerMode) -> TimeInterval? {
        let progress: TimeInterval
        if let end = session.countdownEnd { progress = now - end }
        else if session.phase == .measuring || (mode == .elapsed && history.automaticRest) {
            progress = history.reading(mode, session: session, at: now)
        } else { return nil }
        return 1 - (progress - floor(progress))
    }
}
