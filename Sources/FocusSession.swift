import Foundation

/// A selected app starts the session. Once started, any app can keep it alive.
/// Times are readings of one continuous monotonic clock, including sleep.
struct FocusSession {
    enum Phase: Equatable {
        case outside, waiting, measuring, paused, resting
    }
    enum ScreenLockChange { case locked, unlocked }

    static let restLength: TimeInterval = 300
    static let maximumLockBreak: TimeInterval = 2 * 3600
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
    private var lastWake: TimeInterval = -.infinity
    private(set) var lastInput: TimeInterval?
    // Set for one observation, even if the same sample starts a new session.
    private(set) var automaticRestStart: TimeInterval?
    private(set) var lockStartedAt: TimeInterval?
    // Published only on the unlock sample. An overlong lock contributes nothing.
    private(set) var lockBreakStart: TimeInterval?
    private struct FollowUp {
        let prompt: ReminderPrompt
        let originalGoal: TimeInterval
        var due: TimeInterval
        var response: ReminderPrompt.Response = .unanswered
    }
    private var followUp: FollowUp?

    var started: Bool { lastInput != nil || elapsed > 0 }
    func canStartLockBreak(automaticRest: Bool) -> Bool {
        !paused && (started || restEnd != nil || automaticRest)
    }

    // Only this part of an input gap is still eligible for reclassification.
    var pendingRestStart: TimeInterval? { lastInput.map { max($0, lastWake) } }
    var workCutoff: TimeInterval? {
        guard selectedFront, phase == .measuring, let lastInput, lastInput >= lastWake else { return nil }
        return lastInput + idleLimit
    }
    // Extensions move the reminder. A goal edited after it first rang applies next stretch.
    var stretchGoal: TimeInterval { followUp?.originalGoal ?? goal }
    var reminderAt: TimeInterval { followUp?.due ?? goal }
    var reminderPrompt: ReminderPrompt? { followUp?.prompt }
    var hasReminded: Bool { followUp != nil }

    /// One-time handoff of a running timer during an upgrade.
    /// Work totals are checkpointed by the old process and must not be replayed.
    mutating func resumeAfterUpdate(seconds: Int, followUpIn remaining: Int? = nil) {
        guard time == 0, !started, seconds > 0, UInt32(exactly: seconds) != nil else { return }
        let carried = TimeInterval(seconds)
        if let remaining {
            guard remaining > 0, TimeInterval(remaining) <= Self.extensionLength else { return }
            let due = carried + TimeInterval(remaining)
            let last = due - Self.extensionLength
            guard last >= goal else { return }
            // Older versions only expose the clock and countdown. Recover at
            // most three transitions, without inventing an earlier response.
            var prompt = ReminderPrompt(minutes: Int(last / 60))
            var boundary = goal + Self.extensionLength
            while boundary <= last && prompt.stage != .insistent {
                prompt = prompt.next(at: prompt.minutes, after: .unanswered)
                boundary += Self.extensionLength
            }
            followUp = FollowUp(prompt: prompt, originalGoal: goal, due: due)
        } else if carried >= goal {
            return
        }
        elapsed = carried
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
                          outsideApp: String? = nil, blocked: Bool = false,
                          lock: ScreenLockChange? = nil) -> Bool {
        automaticRestStart = nil
        lockBreakStart = nil
        guard now >= time else { return false }
        if lock == .locked, blocked, !paused, lockStartedAt == nil {
            lockStartedAt = now
        } else if lock == .unlocked, let start = lockStartedAt {
            lockStartedAt = nil
            if now > start {
                if now - start <= Self.maximumLockBreak { lockBreakStart = start }
                if started { reset() }
            }
        }
        let previous = time
        let wasSuspended = suspended
        let wasSelected = selectedFront
        let endingBreak = restEnd
        time = now
        suspended = blocked
        if wasSuspended && !blocked { lastWake = now }
        selectedFront = selected
        if paused { return false }
        if let end = restEnd {
            guard now >= end else { return false }
            restEnd = nil
        }

        let sample = inputAt.flatMap { t -> TimeInterval? in
            guard !blocked, t.isFinite, t >= lastWake, t <= now else { return nil }
            if let endingBreak {
                guard t >= endingBreak else { return nil }
                return t
            }
            if wasSuspended || (lastInput == nil && !wasSelected) {
                // The click that brought the app forward may precede the notification.
                return t >= now - 1 ? now : nil
            }
            return t > previous ? t : nil
        }

        if let lastInput, (sample ?? now) - lastInput >= Self.restLength {
            // A dark screen can wake without user input. Keep the five-minute
            // deadline, but never reclaim time across a lock or sleep.
            automaticRestStart = pendingRestStart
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

        // Hold a due follow-up during a possible break. Fresh input releases
        // it once, while five full idle minutes clear it in reset() above.
        guard countdownEnd == nil, elapsed + 0.000_001 >= reminderAt else { return false }
        let minutes = Int((elapsed + 0.000_001) / 60)
        let prompt = followUp.map { $0.prompt.next(at: minutes, after: $0.response) }
            ?? ReminderPrompt(minutes: minutes, session: generation)
        followUp = FollowUp(prompt: prompt, originalGoal: stretchGoal, due: elapsed + Self.extensionLength)
        return true
    }

    mutating func extendFocus() {
        followUp?.response = .extended
        followUp?.due = elapsed + Self.extensionLength
    }

    mutating func dismissReminder() {
        followUp?.response = .dismissed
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
        if countdownEnd != nil { return max(0, min(2, Self.restLength - idle)) }
        let check = idle < idleLimit ? idleLimit - idle : min(60, idleLimit)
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
        restEnd = nil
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
