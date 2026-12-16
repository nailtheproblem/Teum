import Foundation

/// A selected app starts the session. Once started, any app can keep it alive.
/// Times are readings of one continuous monotonic clock, including sleep.
struct FocusSession {
    enum Phase: Equatable {
        case outside, waiting, measuring, paused, resting
    }

    static let restLength: TimeInterval = 300
    static let extensionLength: TimeInterval = 10 * 60
    var goal: TimeInterval = 45 * 60
    var idleLimit: TimeInterval = 60
    var interruptions = InterruptionLog()

    private(set) var elapsed: TimeInterval = 0
    private(set) var generation: UInt64 = 0
    private(set) var time: TimeInterval = 0
    private(set) var restEnd: TimeInterval?
    private(set) var paused = false
    private var selectedFront = false
    private var suspended = false
    private(set) var lastInput: TimeInterval?
    // Set for one observation, even if the same sample starts a new session.
    private(set) var automaticRestStart: TimeInterval?
    private var followUp: TimeInterval?

    var started: Bool { lastInput != nil || elapsed > 0 }
    var workCutoff: TimeInterval? {
        guard selectedFront, phase == .measuring, let lastInput else { return nil }
        return lastInput + idleLimit
    }
    var reminderAt: TimeInterval { followUp ?? goal }
    var hasReminded: Bool { followUp != nil }

    /// One-time handoff of a running, pre-reminder timer during an upgrade.
    /// Work totals are checkpointed by the old process and must not be replayed.
    mutating func resumeAfterUpdate(seconds: Int) {
        guard time == 0, !started, seconds > 0, Double(seconds) < goal else { return }
        elapsed = Double(seconds)
        lastInput = time
    }

    // A possible break is reversible. Brief breaks in input are still desk
    // time, but the countdown gives feedback after a movement reminder.
    var countdownEnd: TimeInterval? {
        if let restEnd { return restEnd }
        guard hasReminded, let lastInput, time >= lastInput + idleLimit else { return nil }
        return lastInput + Self.restLength
    }

    var phase: Phase {
        if paused { return .paused }
        if restEnd != nil { return .resting }
        if suspended { return .outside }
        if lastInput != nil { return .measuring }
        return selectedFront || started ? .waiting : .outside
    }

    /// outsideApp is optional analytics data only. Neither its presence nor
    /// its value can pause, start, reset or extend the movement clock.
    @discardableResult
    mutating func advance(to now: TimeInterval, selected: Bool, inputAt: TimeInterval?,
                          outsideApp: String? = nil, blocked: Bool = false) -> Bool {
        automaticRestStart = nil
        guard now >= time else { return false }
        let previous = time
        let wasSuspended = suspended
        let wasSelected = selectedFront
        let endingBreak = restEnd
        time = now
        suspended = blocked
        selectedFront = selected
        if paused { return false }
        if let end = restEnd {
            guard now >= end else { return false }
            restEnd = nil
        }

        let sample = inputAt.flatMap { t -> TimeInterval? in
            guard !blocked, t.isFinite, t <= now else { return nil }
            if let endingBreak { return t >= endingBreak ? t : nil }
            if wasSuspended || (lastInput == nil && !wasSelected) {
                // The click that brought the app forward may precede the notification.
                return t >= now - 1 ? now : nil
            }
            return t > previous ? t : nil
        }

        if let lastInput, (sample ?? now) - lastInput >= Self.restLength {
            automaticRestStart = lastInput
            // Don't attribute the five minutes of inactivity to an open chat.
            interruptions.returned(at: lastInput)
            reset()
            selectedFront = selected
        }
        if lastInput != nil {
            if !wasSuspended { elapsed += now - previous }
            if let sample { lastInput = sample }
        } else if !blocked, selected || started, let sample {
            lastInput = sample
            elapsed += now - sample
        }

        if blocked {
            interruptions.returned(at: now)
            return false
        }
        guard lastInput != nil else { return false }

        if !selected, let outsideApp {
            interruptions.switched(to: outsideApp, at: now)
        } else {
            interruptions.returned(at: now)
        }

        guard elapsed + 0.000_001 >= reminderAt else { return false }
        extendFocus()
        return true
    }

    mutating func extendFocus() {
        followUp = elapsed + Self.extensionLength
    }

    /// Display ticks are independent from these less frequent input checks.
    var nextDelay: TimeInterval? {
        if paused || suspended { return nil }
        if let restEnd { return max(0, restEnd - time) }
        guard let lastInput else {
            if started { return 2 }
            return selectedFront ? 4 : nil
        }
        let idle = time - lastInput
        let check = idle < idleLimit ? idleLimit - idle : (hasReminded ? 2 : min(60, idleLimit))
        return max(0, min(check, Self.restLength - idle, reminderAt - elapsed))
    }

    mutating func reset() {
        generation &+= 1
        if started {
            interruptions.returned(at: time)
            interruptions.finish()
        }
        elapsed = 0
        lastInput = nil
        followUp = nil
        selectedFront = false
    }

    mutating func setPaused(_ flag: Bool) {
        interruptions.returned(at: time)
        paused = flag
        selectedFront = false
        lastInput = nil
        restEnd = nil
    }

    mutating func beginRest() {
        reset()
        setPaused(false)
        restEnd = time + Self.restLength
    }
}
