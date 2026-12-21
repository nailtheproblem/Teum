import Foundation

struct InterruptionTime: Codable, Equatable {
    var visits = 0
    var seconds = 0.0

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(visits: lhs.visits + rhs.visits, seconds: lhs.seconds + rhs.seconds)
    }

    var description: String {
        let count = localized(visits == 1 ? "1 visit" : "\(visits) visits", "\(visits)회")
        return "\(count) · \(durationText(seconds))"
    }
}

struct InterruptionSummary: Codable, Equatable {
    var kakao = InterruptionTime()
    var messenger = InterruptionTime()
    var other = InterruptionTime()
    var messages: InterruptionTime { kakao + messenger }
    var total: InterruptionTime { messages + other }
    var suggestFocus: Bool { messages.visits >= 2 || messages.seconds >= 60 }

    mutating func add(appID: String, duration: TimeInterval) {
        guard duration >= 1 else { return }
        let segment = InterruptionTime(visits: 1, seconds: duration)
        switch appID {
        case "com.kakao.KakaoTalkMac":
            kakao = kakao + segment
        case "com.tinyspeck.slackmacgap", "com.hnc.Discord", "ru.keepcoder.Telegram",
             "org.telegram.desktop", "com.tdesktop.Telegram", "net.whatsapp.WhatsApp", "com.apple.MobileSMS",
             "org.whispersystems.signal-desktop", "com.linecorp.Line":
            messenger = messenger + segment
        default:
            other = other + segment
        }
    }
}

/// Keep only category totals. The current foreground ID is transient.
/// Close each visit on a switch or at the last input before an automatic break.
struct InterruptionLog {
    struct Previous: Codable, Equatable {
        let summary: InterruptionSummary
        var pendingTip: Bool
    }

    private(set) var current = InterruptionSummary()
    var previous: Previous?
    private var visit: (id: String, since: TimeInterval)?

    mutating func switched(to app: String, at time: TimeInterval) {
        guard visit?.id != app else { return }
        returned(at: time)
        guard app != Bundle.main.bundleIdentifier else { return }
        switch app {
        case "com.apple.loginwindow", "com.apple.controlcenter", "com.apple.systemuiserver",
             "com.apple.dock":
            break
        default:
            visit = (app, time)
        }
    }

    mutating func returned(at time: TimeInterval) {
        if let visit { current.add(appID: visit.id, duration: time - visit.since) }
        visit = nil
    }

    func includingOpenVisit(at time: TimeInterval) -> InterruptionSummary {
        var copy = self
        copy.returned(at: time)
        return copy.current
    }

    mutating func finish() {
        previous = Previous(summary: current, pendingTip: current.suggestFocus)
        current = InterruptionSummary()
        visit = nil
    }

    mutating func takeTip() -> InterruptionSummary? {
        guard previous?.pendingTip == true else { return nil }
        previous?.pendingTip = false
        return previous?.summary
    }
}
