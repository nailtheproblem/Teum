/// A value shared by the session and the independent preview. Resolve copy
/// when it is displayed so language changes also apply between reminders.
struct ReminderPrompt: Equatable {
    enum Stage { case gentle, nudge, firm, insistent }
    enum Response: CaseIterable { case unanswered, dismissed, extended }

    private(set) var minutes: Int
    private(set) var stage: Stage = .gentle
    private(set) var previous: Response = .unanswered
    private var variant: Int

    init(minutes: Int, session: UInt64 = 0) {
        self.minutes = minutes
        variant = Int(session % 3)
    }

    func next(at minutes: Int, after response: Response) -> Self {
        var next = self
        next.minutes = minutes
        next.previous = response
        switch stage {
        case .gentle: next.stage = .nudge
        case .nudge: next.stage = .firm
        case .firm: next.stage = .insistent
        case .insistent: next.variant = (variant + 1) % 3
        }
        return next
    }

    var heading: String {
        switch stage {
        case .gentle: return localized("\(minutes) minutes already", "벌써 \(minutes)분이네")
        case .nudge: return localized("That’s \(minutes) minutes now", "어느새 \(minutes)분이야")
        case .firm: return localized("Hey, it’s been \(minutes) minutes", "친구야, 벌써 \(minutes)분이야")
        case .insistent:
            switch variant {
            case 0: return localized("\(minutes) minutes. Let’s get up!", "\(minutes)분째야. 이제 일어나자!")
            case 1: return localized("\(minutes) minutes! Up we get.", "벌써 \(minutes)분! 진짜 일어날 시간")
            default: return localized("\(minutes) minutes. Break time!", "\(minutes)분이나 됐어. 이젠 쉬자!")
            }
        }
    }

    var message: String {
        let extra = Int(FocusSession.extensionLength / 60)
        let pause = Int(FocusSession.restLength / 60)
        switch stage {
        case .gentle:
            switch variant {
            case 0: return localized("Want to get up and grab some water?", "슬슬 일어나서 물 한 잔 마실까?")
            case 1: return localized("How about a \(pause)-minute stretch?", "기지개 한번 켜고 \(pause)분만 쉴까?")
            default: return localized("Fancy a little walk?", "잠깐 일어나서 좀 걸을까?")
            }
        case .nudge:
            switch previous {
            case .extended: return localized("Your \(extra) minutes are up. Ready to move?", "아까 그 \(extra)분 다 됐어. 슬슬 일어날까?")
            case .dismissed: return localized("Better time for a walk?", "아까는 바빴지? 이제 좀 걸을까?")
            case .unanswered: return localized("How do your shoulders feel? Stretch?", "어깨 안 뻐근해? 기지개 한번 켜자.")
            }
        case .firm:
            switch previous {
            case .extended: return localized("How’s your neck? Let’s get up for real.", "너 목 안 아파? 이제 진짜 일어나자.")
            case .dismissed: return localized("Just one more thing? Let’s stand first.", "딱 하나만 더? 일단 일어나자.")
            case .unanswered: return localized("Neck getting stiff? Let’s take a walk.", "목 안 뻐근해? 이젠 좀 걷자.")
            }
        case .insistent:
            switch (previous, variant) {
            case (.extended, 0): return localized("Hands off the keys. Just \(pause) minutes.", "딱 \(pause)분만. 일단 키보드에서 손 떼자.")
            case (.extended, 1): return localized("Another \(extra) gone! Let’s grab water.", "이번 \(extra)분도 끝! 물 마시러 가자.")
            case (.extended, _): return localized("Let’s take \(pause) before the next \(extra).", "다음 \(extra)분 전에 \(pause)분만 걷고 오자.")
            case (.dismissed, 0): return localized("One big stretch before you close this!", "닫기 전에 기지개 딱 한 번만!")
            case (.dismissed, 1): return localized("How about closing this standing up?", "이번엔 일어나서 닫아 볼까?")
            case (.dismissed, _): return localized("One lap around the room. Come on!", "방 한 바퀴만 돌고 오자. 응?")
            case (.unanswered, 0): return localized("Let’s walk over to the window.", "화면은 잠깐 두고 창가까지 걷자.")
            case (.unanswered, 1): return localized("Let’s go refill that water glass.", "물 한 잔 따라 오자. 지금!")
            case (.unanswered, _): return localized("Save your spot. It’s time for a walk.", "여기까지만 저장하고 한 바퀴 돌자.")
            }
        }
    }
}
