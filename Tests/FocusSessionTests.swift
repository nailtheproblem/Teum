import Foundation

@main
struct Tests {
    static var checks = 0

    static func check(_ condition: @autoclosure () -> Bool, _ label: String, line: Int = #line) {
        guard condition() else { fatalError("Line \(line): \(label)") }
        checks += 1
    }

    static func main() {
        testFocusAdvice()
        testActivityHours()
        var upgraded = FocusSession()
        upgraded.resumeAfterUpdate(seconds: -1)
        upgraded.resumeAfterUpdate(seconds: 2700)
        check(!upgraded.started, "Ignore out of range handoffs")
        upgraded.resumeAfterUpdate(seconds: 452)
        upgraded.resumeAfterUpdate(seconds: 200)
        upgraded.advance(to: 4, selected: true, inputAt: 4)
        check(upgraded.elapsed == 456 && upgraded.reminderAt == 2700, "Carry over once without changing the goal")
        var s = FocusSession()
        check(s.nextDelay == nil, "No background polling for unrelated apps")
        s.advance(to: 0, selected: true, inputAt: 0)
        check(s.nextDelay == 60, "Start by scheduling the idle boundary")
        for minute in 1..<45 {
            let t = Double(minute * 60)
            check(!s.advance(to: t, selected: true, inputAt: t - 1), "Too early")
        }
        check(!s.advance(to: 2699.75, selected: true, inputAt: 2699), "Before 45:00")
        check(s.nextDelay == 0.25, "Use exact remaining time")
        check(s.advance(to: 2700, selected: true, inputAt: 2699), "Exactly one reminder at 45:00")
        check(!s.advance(to: 2700, selected: true, inputAt: 2699), "Do not duplicate")
        check(s.elapsed == 2700 && s.reminderAt == 3300, "Keep counting until a real break")
        let firstBanner = s
        for i in 1...20 {
            let t = 2700 + Double(30 * i)
            check(s.advance(to: t, selected: true, inputAt: t) == (i == 20), "Unanswered reminder")
        }
        check(s.elapsed == 3300 && s.reminderAt == 3900, "No reset on the follow-up")
        s = firstBanner
        s.advance(to: 2759, selected: true, inputAt: 2699)
        check(s.countdownEnd == 2999 && s.restEnd == nil, "Detect a possible break from the last input")
        s.advance(to: 2999, selected: true, inputAt: 2699)
        check(s.elapsed == 0 && s.reminderAt == s.goal && !s.hasReminded, "No click needed to finish resting")
        s = firstBanner
        s.advance(to: 2705, selected: true, inputAt: 2705)
        s.extendFocus()
        check(s.reminderAt == 3305, "Delay from the actual button click")
        let kakao = "com.kakao.KakaoTalkMac"
        s.advance(to: 2710, selected: false, inputAt: 2710, outsideApp: kakao)
        check(s.nextDelay == 60 && s.phase == .measuring, "Switching to KakaoTalk never stops the desk clock")
        s.advance(to: 2770, selected: false, inputAt: 2765, outsideApp: kakao)
        check(s.countdownEnd == nil && s.elapsed == 2770, "A chat is not a break")
        let outside = s
        s.advance(to: 2830, selected: true, inputAt: 2830)
        check(s.countdownEnd == nil && s.elapsed == 2830, "Include the interruption in movement time")
        check(s.interruptions.current.kakao == InterruptionTime(visits: 1, seconds: 120), "One long visit")
        check(s.interruptions.current.suggestFocus, "Long messenger visit merits a tip")
        for i in 1...19 {
            let t = 2830 + Double(25 * i)
            check(s.advance(to: t, selected: i < 3, inputAt: t) == (i == 19), "Include interruptions in the 10-minute extension")
        }
        s.beginRest()
        check(!s.hasReminded && s.elapsed == 0 && s.restEnd == 3605, "Explicit rest clears the follow-up")
        s = outside
        s.advance(to: 2825, selected: false, inputAt: 2765, outsideApp: kakao)
        check(s.countdownEnd == 3065, "Automatic break uses the last input in any app")
        s.advance(to: 3065, selected: false, inputAt: 2765, outsideApp: kakao)
        check(s.elapsed == 0 && s.countdownEnd == nil && s.nextDelay == nil, "Reset after five idle minutes in chat")
        check(s.interruptions.previous?.summary.kakao.seconds == 55, "Exclude inactivity from open chat")
        s.advance(to: 3070, selected: false, inputAt: 3070, outsideApp: kakao)
        check(!s.started, "A non-work app cannot start the next session")

        s = FocusSession()
        s.advance(to: 0, selected: false, inputAt: nil, outsideApp: kakao)
        s.advance(to: 5, selected: true, inputAt: 5)
        s.advance(to: 15, selected: false, inputAt: nil, outsideApp: kakao)
        s.advance(to: 15.4, selected: true, inputAt: 15.4)
        check(s.interruptions.current.total.visits == 0, "Skip startup and subsecond switches")
        s.advance(to: 20, selected: false, inputAt: nil, outsideApp: kakao)
        s.advance(to: 25, selected: false, inputAt: nil, outsideApp: kakao)
        let live = s.interruptions.includingOpenVisit(at: 27)
        check(live.kakao.seconds == 7 && s.interruptions.current.kakao.seconds == 0, "Live count is provisional")
        s.advance(to: 27, selected: false, inputAt: nil, outsideApp: "com.apple.finder")
        s.advance(to: 33, selected: true, inputAt: 33)
        check(s.interruptions.current.kakao.seconds == 7 && s.interruptions.current.other.seconds == 6, "Track switch duration")
        check(!s.interruptions.current.suggestFocus, "No tip for one short messenger visit")
        s.advance(to: 50, selected: false, inputAt: nil, outsideApp: kakao)
        s.advance(to: 61, selected: true, inputAt: 61)
        check(s.interruptions.current.kakao == InterruptionTime(visits: 2, seconds: 18), "Repeated visits")
        s.advance(to: 80, selected: false, inputAt: nil, outsideApp: "com.tinyspeck.slackmacgap")
        s.advance(to: 85, selected: true, inputAt: 85)
        s.advance(to: 90, selected: false, inputAt: nil, outsideApp: kakao)
        s.advance(to: 100, selected: false, inputAt: nil, blocked: true)
        s.advance(to: 190, selected: true, inputAt: 190)
        check(abs(s.elapsed - 95) < 0.01, "Exclude the lock interval only")
        check(s.interruptions.current.messages == InterruptionTime(visits: 4, seconds: 33), "Count chat only until lock")
        s.beginRest()
        check(s.interruptions.current.total.visits == 0, "Fresh session starts empty")
        let previous = s.interruptions.previous!
        let stored = try! JSONEncoder().encode(previous)
        check(!String(decoding: stored, as: UTF8.self).contains(kakao), "Never persist app IDs in the summary")
        check(s.interruptions.takeTip()?.messages.seconds == 33 && s.interruptions.takeTip() == nil, "Tip only once")

        s = FocusSession()
        s.advance(to: 10, selected: false, inputAt: 10)
        s.advance(to: 20, selected: true, inputAt: 10)
        check(s.phase == .waiting, "Old input in another app cannot start work")
        s.advance(to: 24, selected: true, inputAt: 21)
        check(s.elapsed == 3, "Backdate to actual input on resumption")
        s.advance(to: 45, selected: true, inputAt: 45)
        s.advance(to: 65, selected: false, inputAt: nil)
        check(s.elapsed == 44, "Switching between selected apps preserves work")
        s.advance(to: 150, selected: false, inputAt: 150)
        s.advance(to: 160, selected: true, inputAt: 160)
        s.advance(to: 180, selected: false, inputAt: nil)
        check(s.elapsed == 159, "Every brief departure counts")
        s.advance(to: 480, selected: false, inputAt: nil)
        check(s.elapsed == 0 && s.nextDelay == nil, "Five minutes without any input")
        s.advance(to: 490, selected: true, inputAt: 490)
        s.advance(to: 550.3, selected: true, inputAt: 490)
        check(s.phase == .measuring && s.workCutoff == 550, "Reading still counts for movement, work credit is capped")
        s.advance(to: 590, selected: true, inputAt: 588)
        check(s.elapsed == 100, "Include a short gap while seated")
        s.advance(to: 888, selected: true, inputAt: 588)
        check(s.elapsed == 0 && s.phase == .waiting, "After idle reset, wait for fresh input")
        s.advance(to: 900, selected: true, inputAt: 899)
        s.advance(to: 959.2, selected: true, inputAt: 955)
        check(abs(s.elapsed - 60.2) < 0.0001, "Late timer counts only once")
        s.advance(to: 1020, selected: true, inputAt: 1019)
        s.setPaused(true)
        s.advance(to: 1300, selected: true, inputAt: 1300)
        check(s.elapsed == 121 && s.nextDelay == nil, "Pause freezes the session")
        s.setPaused(false)
        s.advance(to: 1301, selected: true, inputAt: 1301)
        s.advance(to: 1311, selected: true, inputAt: 1311)
        check(s.elapsed == 131, "Resume without counting the pause")
        s.beginRest()
        check(s.nextDelay == 300 && s.elapsed == 0, "Manual break")
        s.advance(to: 1610, selected: true, inputAt: 1610)
        check(s.phase == .resting, "Do not count input on a break")
        s.advance(to: 1611, selected: true, inputAt: 1611)
        check(s.phase == .measuring && s.elapsed == 0, "End of break")
        s.advance(to: 1630, selected: false, inputAt: nil, blocked: true)
        s.advance(to: 20000, selected: true, inputAt: 19999.8)
        check(s.elapsed == 0, "Sleeping through a deadline must not trigger a reminder")
        s.reset()
        s.goal = 25 * 60
        s.idleLimit = 30
        s.advance(to: 20010, selected: true, inputAt: 20010)
        for i in 1...50 {
            let t = 20010 + Double(i * 30)
            check(s.advance(to: t, selected: i < 4, inputAt: t - 1) == (i == 50), "Alternate settings, outside apps")
        }

        let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        var ledger = WorkLedger(date: day)
        var session = FocusSession()
        for t in stride(from: 0, through: 2700, by: 30) {
            let now = Double(t)
            let id: String? = t < 1200 ? "T3 Code" : (t < 1500 ? nil : "Chrome")
            let alert = session.advance(to: now, selected: id != nil, inputAt: now, outsideApp: id == nil ? kakao : nil)
            ledger.record(session, date: day.addingTimeInterval(now), app: id)
            if t == 0 { ledger.choose("Development") }
            if t == 1500 { ledger.choose("Documentation") }
            check(alert == (t == 2700), "Movement reminder at 45:00, regardless of chat")
        }
        check(session.elapsed == 2700 && session.interruptions.current.kakao.seconds == 300, "Active five-minute chat")
        check(ledger.today.apps == ["T3 Code":1200, "Chrome":1200], "40 work minutes inside 45 desk minutes")
        check(ledger.today.tasks == ["Development":1200, "Documentation":1200], "Attribute using the task selected before the switch")
        session.advance(to: 2990, selected: false, inputAt: 2990)
        ledger.record(session, date: day.addingTimeInterval(2990), app: nil)
        check(ledger.today.apps["Chrome"] == 1260, "Idle time capped for work totals")
        check(WorkLedger.ranked(ledger.today.tasks).first?.key == "Documentation", "Rank by time spent")
        let data = ledger.checkpoint(at: 3000)!
        check(WorkLedger(data: data, date: day).today == ledger.today, "Same-day recovery")
        ledger.choose(nil)
        check(ledger.checkpoint(at: 3001) == nil, "Coalesce writes")
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: ledger.today.start)!
        session.advance(to: 3010, selected: true, inputAt: 3010)
        ledger.record(session, date: midnight.addingTimeInterval(-10), app: "Zen")
        session.advance(to: 3025, selected: false, inputAt: 3025)
        ledger.record(session, date: midnight.addingTimeInterval(5), app: nil)
        check(ledger.today.total == 5 && ledger.today.tasks.isEmpty, "Split a midnight crossing")
        check(WorkLedger(data: data, date: midnight).today.apps.isEmpty, "Expire yesterday on launch")
        check(ledger.today.spans.map(\.seconds) == [5], "Clip detail at local midnight")
        check(ledger.today.hours[0]?.work == 5 && ledger.today.hours.count == 1, "Only today after midnight")
        ledger = WorkLedger(date: day)
        session = FocusSession()
        func observe(_ t: Double, _ input: Double?, _ app: String? = "Zen", blocked: Bool = false) {
            session.advance(to: t, selected: app != nil && !blocked, inputAt: input, blocked: blocked)
            ledger.record(session, date: day.addingTimeInterval(t), app: app, blocked: blocked, inputAt: input)
        }
        ledger.choose("Development")
        for t in stride(from: 0, through: 1500, by: 30) { observe(Double(t), Double(t)) }
        session.beginRest()
        observe(1500, nil)
        observe(1580, nil)
        observe(1800, 1800)
        for t in stride(from: 1830, through: 3000, by: 30) { observe(Double(t), Double(t)) }
        check(ledger.today.spans.map(\.kind) == [.work, .manual, .work], "Work / rest / return")
        check(ledger.today.spans.map(\.seconds) == [1500, 300, 1200], "25 min, 5 min, 20 min")
        observe(3060, 3000)
        check(ledger.today.total == 2760, "Allow reading before confirmed rest")
        observe(3300, 3000)
        observe(3420, 3420)
        observe(3460, 3460)
        check(ledger.today.spans.map(\.seconds) == [1500, 300, 1200, 420, 40], "Restore the full automatic break exactly once")
        check(ledger.today.tasks["Development"] == 2740 && ledger.today.total == 2740, "No overlap with work totals")
        check(ledger.today.hours[1]?.tasks["Development"] == 2740 && ledger.today.hours[1]?.rest == 720,
              "Rollback provisional work before adding automatic rest")
        check(ledger.today.spans[3].start == day.addingTimeInterval(3000), "Break starts at last input")
        let savedDay = ledger.checkpoint(at: 3460, force: true)!
        check(WorkLedger(data: savedDay, date: day).today == ledger.today, "Recover chronology")
        observe(3470, nil, blocked: true)
        observe(4000, 4000)
        observe(4030, 4030)
        check(ledger.today.spans.suffix(2).map(\.seconds) == [50,30], "Sleep is unmeasured")
        session.setPaused(true)
        observe(4030, nil)
        session.setPaused(false)
        observe(4630, 4630)
        observe(4640, 4640)
        check(ledger.today.spans.last?.seconds == 10, "Pause excluded")
        session.beginRest()
        observe(4640, nil)
        session.setPaused(false)
        observe(4675, 4675)
        observe(4700, 4700)
        check(ledger.today.spans.suffix(2).map(\.seconds) == [35,25], "End a manual break early")
        observe(4710, 4710, "Chrome")
        observe(4720, 4720, nil)
        observe(4750, 4750)
        observe(4770, 4770)
        check(ledger.today.spans.last?.seconds == 65, "App switches stay in one work span, excluding time away")
        observe(4830, 4770)
        ledger.clear()
        observe(5070, 4770)
        check(ledger.today.spans.isEmpty && ledger.today.total == 0, "Clearing cannot restore provisional work")
        check(ledger.today.hours.isEmpty, "Clear every hour")
        let legacy = try! JSONSerialization.data(withJSONObject: ["start": Calendar.current.startOfDay(for: day).timeIntervalSinceReferenceDate, "apps": ["Zen": 30], "tasks": [:]])
        ledger = WorkLedger(data: legacy, date: day)
        check(ledger.today.total == 30 && ledger.today.spans.isEmpty, "Keep old totals without invented spans")
        session = FocusSession()
        observe(0, 0)
        observe(60, 60)
        observe(120, 60)
        observe(360, 60)
        observe(364, 362)
        observe(382, 382)
        check(ledger.today.spans.map(\.seconds) == [60, 302, 20], "Resume at actual input between two checks")
        check(ledger.today.total == 110, "Legacy work is preserved after reclassifying an idle tail")
        observe(442, 382)
        observe(690, 685)
        check(ledger.today.spans.suffix(2).map(\.seconds) == [303,5], "Late sample confirms break and resumption together")
        observe(695, 695)
        session.reset()
        observe(695, 695)
        observe(705, 705)
        check(ledger.today.spans.suffix(2).map(\.seconds) == [10,10], "Reset separates work without adding rest")
        session.beginRest()
        observe(705, nil)
        observe(715, nil, blocked: true)
        observe(1400, 1400)
        check(ledger.today.spans.last?.seconds == 10, "Sleeping through a manual break only counts the observed portion")
        observe(1410, 1410)
        let recovered = ledger.checkpoint(at: 1410, force: true)!
        ledger = WorkLedger(data: recovered, date: day)
        session = FocusSession()
        observe(0, 0)
        observe(10, 10)
        check(ledger.today.spans.suffix(2).map(\.seconds) == [10,10], "Never merge work across restarts")
        print("FocusSession: \(checks) checks passed")
    }

    static func testActivityHours() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let nearBoundary = start.addingTimeInterval(10 * 3600 - 15)
        var session = FocusSession()
        var ledger = WorkLedger(date: start)
        func record(_ elapsed: Double, _ name: String?) {
            session.advance(to: elapsed, selected: name != nil, inputAt: elapsed)
            ledger.record(session, date: nearBoundary.addingTimeInterval(elapsed), app: name)
        }
        ledger.choose("Planning")
        record(0, "Zen")
        record(20, "T3 Code")
        record(40, nil)
        record(50, "Chrome")
        ledger.choose(nil)
        record(60, nil)
        let hours = ledger.today.hours
        check(hours.count == 2 && hours[9]?.apps == ["Zen": 15], "Clip the first hour at :00")
        check(hours[10]?.apps == ["Zen": 5, "T3 Code": 20, "Chrome": 10], "Exclude the gap within an hour")
        check(hours[10]?.tasks == ["Planning": 25] && hours[10]?.unassigned == 10, "Split tasks across hours")
        check(hours.values.reduce(0) { $0 + $1.work } == ledger.today.total, "Hourly totals reconcile")
        let saved = ledger.checkpoint(at: 60, force: true)!
        check(WorkLedger(data: saved, date: start).today.hours == hours, "Hours persist independently of the log")

        var legacy = try! JSONSerialization.jsonObject(with: saved) as! [String: Any]
        legacy.removeValue(forKey: "buckets")
        let legacyJSON = try! JSONSerialization.data(withJSONObject: legacy)
        var day = WorkLedger(data: legacyJSON, date: start).today
        check(day.hours[9]?.unattributed == 15 && day.hours[10]?.unattributed == 35,
              "Attribute prior spans to known hours without guessing their app")
        day.append(.init(kind: .manual, start: nearBoundary, end: nearBoundary.addingTimeInterval(45),
                         seconds: 45, task: nil), continuing: false)
        check(day.hours[9]?.rest == 15 && day.hours[10]?.rest == 30 && day.hours[10]?.work == 35,
              "Rest crossing a boundary, no double counting on migration")
        var bucketless = WorkLedger.Day(start: start)
        bucketless.append(.init(kind: .work, start: nearBoundary, end: nearBoundary.addingTimeInterval(35),
                                seconds: 17, task: nil), continuing: false)
        var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(bucketless)) as! [String: Any]
        json.removeValue(forKey: "buckets")
        check(WorkLedger(data: try! JSONSerialization.data(withJSONObject: json), date: start).today.hours.isEmpty,
              "Do not invent the location of an old gap across an hour boundary")
        var drift = WorkLedger.Day(start: start)
        drift.append(.init(kind: .automatic, start: nearBoundary, end: nearBoundary.addingTimeInterval(365.3587),
                           seconds: 365.3611, task: nil), continuing: false)
        var oldBreak = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(drift)) as! [String: Any]
        oldBreak.removeValue(forKey: "buckets")
        let restored = WorkLedger(data: try! JSONSerialization.data(withJSONObject: oldBreak), date: start)
        let rest = restored.today.hours.values.reduce(0) { $0 + $1.rest }
        check(abs(rest - 365.3611) < 0.00001 && restored.today.hours[9]?.rest == 15,
              "A millisecond clock discrepancy cannot drop a cross-hour rest")
    }

    static func testFocusAdvice() {
        var session = FocusSession()
        var advice = FocusAdvice()
        var reads = 0
        func step(_ t: Double, _ ids: Set<UInt32>?, selected: Bool = true, enabled: Bool = true,
                  present: Bool = true, input: Bool = true, blocked: Bool = false) -> FocusReason? {
            session.advance(to: t, selected: selected, inputAt: input ? t : nil,
                            outsideApp: selected ? nil : "com.kakao.KakaoTalkMac", blocked: blocked)
            return advice.update(at: t, session: session, enabled: enabled, watchBanners: true,
                                 canPresent: present, previous: nil) { reads += 1; return ids }
        }
        check(step(0, [1,2,3,4]) == nil, "Ignore pre-existing banners")
        check(step(1, [5]) == nil && reads == 1, "No scan per tick")
        check(step(2, [1,2,3,4]) == nil, "Unchanged IDs")
        check(step(4, [5]) == nil && step(6, [5]) == nil, "Count each new banner once")
        check(step(8, nil) == nil && step(10, [6,7,8]) == nil && reads == 5, "Unavailable source backs off")
        check(step(38, [6,7,8]) == nil, "A source recovery is a new baseline")
        check(step(40, []) == nil && step(42, [6,7]) == nil, "Two fresh appearances plus one earlier banner")
        check(step(126, [8]) == nil, "Oldest banner expired")
        check(step(128, [9], present: false) == nil, "Do not cover another card or a menu")
        check(step(129, [9]) == .banners, "Show once when presentation is possible")
        let before = reads
        session.reset()
        check(step(150, [10,11,12,13]) == nil && reads == before, "Suppression across restarts of the timer")
        advice.suppress(until: 2900)
        check(step(2000, []) == nil && reads == before, "Respect a longer Focus duration")
        check(step(2901, []) == nil && reads == before + 1, "Resume after cooldown")
        check(step(2903, [1,2,3]) == nil, "Three is below threshold")
        check(step(2905, [4], blocked: true) == nil && advice.nextSample == nil, "Stop on lock")
        check(step(2907, [4]) == nil && step(2968, [5], input: false) == nil && advice.nextSample == nil,
              "Re-baseline on unlock and stop when idle")
        check(step(2970, [1,2,3,4], enabled: false) == nil && advice.nextSample == nil, "Disabled")
        check(step(2972, [], selected: false) == nil && advice.nextSample == nil, "No scan away from work")
        session.beginRest()
        check(step(3000, [1,2,3,4]) == nil && advice.nextSample == nil, "Manual rest")
        session = FocusSession()
        advice = FocusAdvice()
        session.goal = 150
        check(step(0, []) == nil && step(30, [1,2,3,4]) == nil && reads == before + 4,
              "Prioritize approaching movement reminder")
        check(step(150, []) == nil && session.hasReminded && advice.nextSample == nil, "No competing advice")
        session = FocusSession()
        advice = FocusAdvice()
        for t in [0.0, 60.0, 310.0] {
            check(step(t, []) == nil && step(t+2, [], selected: false) == nil, "No cold-start tip in chat")
            check(step(t+5, []) == nil, "Three visits outside the five-minute window")
        }
        check(step(320, [], selected: false) == nil && step(325, []) == .messenger, "Rolling five-minute window")
    }
}
