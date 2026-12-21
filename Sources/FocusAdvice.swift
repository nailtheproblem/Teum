import Foundation

enum FocusReason: Equatable {
    case previous(InterruptionSummary)
    case banners
    case messenger

    var detail: String {
        switch self {
        case .previous(let summary):
            let source = summary.messenger.visits == 0 ? localized("KakaoTalk", "카카오톡") : localized("Chat", "메신저")
            return localized("\(source) last session · \(summary.messages.description)", "이전 세션 \(source) · \(summary.messages.description)")
        case .banners:
            return localized("4 or more banners in 2 minutes", "2분 동안 알림 4개 이상")
        case .messenger:
            return localized("3 or more chat visits in 5 minutes", "5분 동안 메신저로 3회 이상 전환")
        }
    }
}

/// Held in memory only. A snapshot contains visible system banner IDs, never
/// their titles or text. Nil means unavailable, not an empty screen.
struct FocusAdvice {
    static let cooldown: TimeInterval = 30 * 60
    private(set) var quietUntil: TimeInterval = 0
    private(set) var nextSample: TimeInterval?
    private var visible: Set<UInt32>?
    private var arrivals = [TimeInterval]()
    private var messages = [TimeInterval]()
    private var lastVisits = 0
    private var sessionID: UInt64?
    private var suggested = false

    mutating func suppress(until end: TimeInterval) {
        quietUntil = max(end, quietUntil)
        clearSignals()
    }

    mutating func clearSignals() {
        arrivals.removeAll()
        messages.removeAll()
        visible = nil
        nextSample = nil
    }

    mutating func resetBaseline() { visible = nil }

    mutating func update(at now: TimeInterval, session: FocusSession, enabled: Bool,
                         watchBanners: Bool, canPresent: Bool, previous: InterruptionSummary?,
                         sample: () -> Set<UInt32>?) -> FocusReason? {
        let visits = session.interruptions.current.messages.visits
        if sessionID != session.generation {
            sessionID = session.generation
            suggested = false
            lastVisits = 0
            clearSignals()
        }
        defer { lastVisits = visits }
        guard enabled, !suggested, now >= quietUntil, session.phase == .measuring,
              !session.hasReminded, session.goal - session.elapsed - (now - session.time) > 120 else {
            clearSignals()
            return nil
        }

        if visits < lastVisits { messages.removeAll() }
        if visits > lastVisits {
            if messages.count == 3 { messages.removeFirst() }
            messages.append(now)
        }

        guard let cutoff = session.workCutoff, now < cutoff else {
            // No scanning outside a selected app. Re-baseline on return.
            visible = nil
            nextSample = nil
            return nil
        }
        messages.removeAll { now - $0 > 300 }
        arrivals.removeAll { now - $0 > 120 }
        if !watchBanners {
            nextSample = nil
            visible = nil
            arrivals.removeAll()
        } else if now + 0.05 >= (nextSample ?? now) {
            let current = sample()
            nextSample = now + (current == nil ? 30 : 2)
            if let current, let visible {
                for id in current where !visible.contains(id) {
                    if arrivals.count == 4 { arrivals.removeFirst() }
                    arrivals.append(now)
                }
            }
            visible = current
        }

        guard canPresent else { return nil }
        let reason: FocusReason
        if arrivals.count >= 4 {
            reason = .banners
        } else if messages.count >= 3 {
            reason = .messenger
        } else if let previous {
            reason = .previous(previous)
        } else {
            return nil
        }
        suggested = true
        suppress(until: now + Self.cooldown)
        return reason
    }
}
