import Foundation

// One synthetic input stream for three independent consumers. Expected durations
// below come from the scripted intervals, never from another consumer's totals.
private struct Trace {
    var session = FocusSession()
    var timer = TimerHistory()
    var ledger: WorkLedger
    var alerts: [Double] = []
    let origin: Date
    let calendar: Calendar
    let history: WorkHistory?

    init(midnight: Double = 43200, date: DateComponents = .init(year: 2027, month: 1, day: 1),
         zone: String = "Asia/Seoul", folder: URL? = nil) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: zone)!
        calendar = cal
        origin = cal.date(from: date)!.addingTimeInterval(-midnight)
        history = folder.map { WorkHistory(directory: $0.appendingPathComponent(UUID().uuidString), calendar: cal) }
        ledger = WorkLedger(date: origin, calendar: cal, history: history)
    }

    mutating func sample(_ time: Double, _ input: Double?, blocked: Bool = false,
                         away: Bool = false, adjustment: Double = 0,
                         lock: FocusSession.ScreenLockChange? = nil) {
        if session.advance(to: time, selected: !blocked && !away, inputAt: input, blocked: blocked, lock: lock) {
            alerts.append(time)
        }
        timer.record(session, inputAt: input, blocked: blocked)
        ledger.record(session, date: origin.addingTimeInterval(time + adjustment),
                      app: away ? nil : "Editor", blocked: blocked, inputAt: input)
    }

    var readings: [Double] {
        [MiniTimerMode.elapsed, .desk, .current].map { timer.reading($0, session: session, at: session.time) }
    }

    var rest: Double {
        timer.reading(.elapsed, session: session, at: session.time)
            - timer.reading(.desk, session: session, at: session.time)
    }
}

extension Tests {
    static func testClockBoundaries() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        testDisplayAndWork()
        testLockAtDeadline()
        testScreenLockBreaks(folder)
        testWakeAcrossMidnight(folder)
        testMidnightReturn(folder)
        testSameDayRelaunch(folder)
        testClockCorrections(folder)
        testDateRevisitAndSkippedDays(folder)
    }

    private static func testScreenLockBreaks(_ folder: URL) {
        let durations: [TimeInterval] = [0, 42, 180, 300, 7199.75, 7200, 7200.25, 12 * 3600]
        for seconds in durations {
            var clock = Trace(midnight: 13 * 3600)
            clock.ledger.choose("Plan")
            clock.sample(0, 0)
            clock.sample(60, 60)
            clock.sample(70, nil, blocked: true, lock: .locked)
            checkReport(clock.ledger.today, work: 70, rest: 0, "Wait for the unlock")
            let end = 70 + seconds
            clock.sample(end, end, lock: .unlocked)
            clock.sample(end, end, lock: .unlocked)
            clock.sample(end + 15, end + 15)
            let rest = seconds <= 7200 ? seconds : 0
            checkReport(clock.ledger.today, work: 85, rest: rest, "Lock lasting \(seconds)")
            check(clock.ledger.today.tasks["Plan"] == 85, "Screen locks never earn task credit")
            check(clock.rest == rest, "Count all qualifying lock time in the elapsed digits")
            if seconds > 0 {
                check(clock.readings == [85 + rest, 85, 15], "Separate desk time, elapsed time and new stretch")
                check(clock.ledger.today.spans.filter { $0.screenLock == true }.count == (rest > 0 ? 1 : 0),
                      "Only qualifying locks receive a label")
            }
        }

        var clock = Trace(midnight: 120, folder: folder)
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(90, nil, blocked: true, lock: .locked)
        clock.sample(270, 269, lock: .unlocked)
        check(clock.session.workCutoff == nil, "The unlock itself cannot reuse input from the locked screen")
        clock.sample(272, 271)
        clock.sample(300, 300)
        let prior = clock.history!.load(clock.origin)
        checkReport(prior, work: 90, rest: 30, "Lock before midnight")
        checkReport(clock.ledger.today, work: 29, rest: 150, "Lock after midnight")
        check(prior?.spans.last?.screenLock == true && clock.ledger.today.spans.first?.screenLock == true,
              "Both sides of midnight keep the screen lock label")
        let saved = clock.ledger.checkpoint(at: 300, force: true)!
        let launch = clock.origin.addingTimeInterval(300)
        let tomorrow = clock.calendar.date(byAdding: .day, value: 1, to: launch)!
        var reopened = WorkLedger(data: saved, date: launch, calendar: clock.calendar, history: clock.history)
        check(reopened.today == clock.ledger.today, "Screen lock duration survives a same-day relaunch")
        let idle = FocusSession()
        reopened.record(idle, date: launch, app: nil)
        reopened.record(idle, date: tomorrow, app: nil)
        check(!reopened.today.hasActivity && clock.history?.load(launch) == clock.ledger.today,
              "The next rollover preserves the lock without another copy")
        let history = WorkHistory(directory: folder.appendingPathComponent("late-launch"), calendar: clock.calendar)
        let late = WorkLedger(data: saved, date: tomorrow, calendar: clock.calendar, history: history)
        check(!late.today.hasActivity && history.load(launch) == clock.ledger.today,
              "A later launch recovers the same report for its original date")

        for duration in [7200.0, 7200.25] {
            clock = Trace(midnight: 120, folder: folder)
            clock.sample(0, 0)
            clock.sample(30, nil, blocked: true, lock: .locked)
            clock.sample(30 + duration, nil, lock: .unlocked)
            let counted = duration == 7200
            checkReport(clock.history?.load(clock.origin), work: 30, rest: counted ? 90 : 0,
                        "Apply the lock limit before midnight splitting")
            checkReport(clock.ledger.today, work: 0, rest: counted ? 7110 : 0, "Remainder on the unlock date")
            if counted {
                let hours = clock.ledger.today.hours
                check(hours[0]?.rest == 3600 && hours[1]?.rest == 3510, "Split a two-hour lock by clock hour")
            } else {
                check(!clock.ledger.today.hasActivity, "An overlong lock does not create a calendar entry")
            }
        }

        clock = Trace()
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.session.beginRest()
        clock.sample(60, nil)
        clock.sample(90, nil, blocked: true, lock: .locked)
        clock.sample(200, nil, lock: .unlocked)
        check(clock.session.restEnd == 360, "A screen lock does not extend the manual countdown")
        clock.sample(360, 360)
        checkReport(clock.ledger.today, work: 60, rest: 300, "Lock inside a manual break")
        check(clock.rest == 300, "Manual and locked time never overlap")

        clock = Trace()
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.session.beginRest()
        clock.sample(60, nil)
        clock.sample(90, nil, blocked: true, lock: .locked)
        clock.sample(500, 499, lock: .unlocked)
        check(clock.session.restEnd == nil && clock.session.workCutoff == nil,
              "An expired manual countdown cannot resume using lock-screen input")
        checkReport(clock.ledger.today, work: 60, rest: 440, "Lock outlasts the manual countdown")
        check(clock.readings == [500, 60, 0], "No overlap past the countdown deadline")

        clock = Trace()
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(360, 60)
        clock.sample(390, nil, blocked: true, lock: .locked)
        clock.sample(510, nil, blocked: true, lock: .unlocked)
        clock.sample(540, 540)
        clock.sample(550, 550)
        checkReport(clock.ledger.today, work: 70, rest: 450, "Unlock before display wake")
        check(clock.rest == 450, "Lock starts exactly at the preceding automatic break's end")

        clock = Trace()
        for t in stride(from: 0.0, through: 2700, by: 60) { clock.sample(t, t) }
        clock.sample(2710, nil, blocked: true, lock: .locked)
        for t in stride(from: 2752.0, through: 5452, by: 60) {
            clock.sample(t, t, lock: t == 2752 ? .unlocked : nil)
        }
        check(clock.alerts == [2700, 5452], "Even a short deliberate lock restarts the 45-minute goal")
        checkReport(clock.ledger.today, work: 5410, rest: 42, "Short lock following a reminder")
    }

    private static func checkReport(_ day: WorkLedger.Day?, work: Double, rest: Double, _ label: String) {
        guard let day else { check(false, "\(label) missing day"); return }
        let hours = day.hours.values
        check(day.total == work && hours.reduce(0) { $0 + $1.work } == work, "\(label) work \(work)")
        check(hours.reduce(0) { $0 + $1.rest } == rest, "\(label) rest \(rest)")
        check(day.spans.reduce(0) { $0 + $1.seconds } == work + rest, "\(label) interval duration")
        check(day.spans.allSatisfy { $0.start >= day.start && $0.end >= $0.start }, "\(label) interval dates")
    }

    private static func testDisplayAndWork() {
        let domain = "TeumTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        check(MiniTimerMode(defaults: defaults) == .elapsed, "Default to elapsed time")
        defaults.set("unknown", forKey: MiniTimerMode.key)
        check(MiniTimerMode(defaults: defaults) == .elapsed, "Ignore an unknown timer preference")
        for limit in [30.0, 60, 90, 120, 180] {
            for chat in [false, true] {
                var clock = Trace()
                clock.session.idleLimit = limit
                for t in stride(from: 0.0, through: 3000, by: 30) {
                    clock.sample(t, t, away: chat && (1200..<1320).contains(t))
                }
                clock.sample(3000 + limit, 3000)
                check(clock.session.countdownEnd == 3300, "All thresholds share the five-minute deadline")
                clock.sample(3299.75, 3000)
                check(clock.readings == [3299.75, 3299.75, 3299.75], "Still a provisional gap")
                clock.sample(3300, 3000)
                clock.sample(3599, 3000)
                clock.sample(3602, 3600)
                for t in stride(from: 3630.0, through: 4020, by: 30) { clock.sample(t, t) }
                for (mode, seconds) in [(MiniTimerMode.elapsed, 4020.0), (.desk, 3420), (.current, 420)] {
                    defaults.set(mode.rawValue, forKey: MiniTimerMode.key)
                    let choice = MiniTimerMode(defaults: defaults)
                    check(choice == mode && clock.timer.reading(choice, session: clock.session, at: 4020) == seconds,
                          "50 + 10 + 7 in \(mode)")
                    clock.sample(4020, 4020)
                }
                check(clock.rest == 600, "Total rest survives the mode changes")
                let reading = TimerReadout(clock.session, at: 4020, history: clock.timer, mode: .elapsed)
                check(reading.fraction == 420.0 / 2700, "Previous work and rest never fill the new stretch")
                checkReport(clock.ledger.today, work: chat ? 3300 : 3420, rest: 600, "50 + 10 + 7")
                check(clock.alerts == [2700] && clock.session.reminderAt == 2700, "Break clears the follow-up")
                for t in stride(from: 4050.0, through: 6300, by: 30) { clock.sample(t, t) }
                check(clock.alerts == [2700, 6300], "Prompt exactly 45 desk minutes after return")
            }
        }

        var clock = Trace()
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(100, 60)
        clock.session.idleLimit = 30
        clock.sample(100, 60)
        clock.sample(140, 60)
        clock.session.idleLimit = 180
        clock.sample(140, 60)
        clock.sample(220, 60)
        clock.sample(360, 60)
        check(clock.readings == [360, 60, 0] && clock.rest == 300, "Change threshold during idle")
        checkReport(clock.ledger.today, work: 60, rest: 300, "Roll back across both threshold changes")
    }

    private static func testLockAtDeadline() {
        for lock in [359.75, 360, 360.25] {
            var clock = Trace()
            clock.sample(0, 0)
            clock.sample(60, 60)
            clock.sample(120, 60)
            clock.sample(lock, nil, blocked: true)
            clock.sample(370, nil, blocked: true)
            clock.sample(390, 390)
            clock.sample(400, 400)
            let rest = lock >= 360 ? lock - 60 : 0
            check(clock.readings == [lock + 10, lock + 10 - rest, 10], "Lock at \(lock) readings")
            check(clock.rest == rest, "Lock at \(lock) rest")
            checkReport(clock.ledger.today, work: lock >= 360 ? 70 : 130, rest: rest, "Lock at \(lock)")
        }
        var clock = Trace()
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.session.beginRest()
        clock.sample(60, nil)
        clock.sample(90, nil, blocked: true)
        clock.sample(240, nil)
        clock.sample(359.75, nil, blocked: true)
        clock.sample(360.25, nil, blocked: true)
        clock.sample(390, 388)
        clock.sample(395, 395)
        clock.sample(405, 405)
        check(clock.readings == [219.75, 70, 10] && clock.rest == 149.75, "Sleep during countdown")
        checkReport(clock.ledger.today, work: 70, rest: 149.75, "Two locks during manual break")

        // The app-activation grace period must not admit a locked-screen event.
        for manual in [false, true] {
            clock = Trace()
            clock.sample(0, 0)
            clock.sample(60, 60)
            if manual { clock.session.beginRest(); clock.sample(60, nil) }
            clock.sample(90, nil, blocked: true)
            clock.sample(361, 360.75)
            clock.sample(390, 360.75)
            check(clock.session.workCutoff == nil && !clock.session.started, "Reject input from before wake")
            checkReport(clock.ledger.today, work: manual ? 60 : 90, rest: manual ? 30 : 0, "Locked input")
            clock.sample(392, 391)
            check(clock.session.elapsed == 1, "Accept actual post-wake input")
        }
    }

    private static func testWakeAcrossMidnight(_ folder: URL) {
        var clock = Trace(midnight: 200, folder: folder)
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(80, nil, blocked: true)
        for t in [100.0, 180, 220, 300, 360] { clock.sample(t, 60) }
        clock.sample(400, 400)
        check(clock.rest == 300 && clock.readings == [380, 80, 0], "Clip rest at wake")
        checkReport(clock.history!.load(clock.origin), work: 80, rest: 100, "From wake to midnight")
        checkReport(clock.ledger.today, work: 0, rest: 200, "From midnight to fresh input")
    }

    private static func testMidnightReturn(_ folder: URL) {
        // The return is first observed at 00:00:02, up to three seconds after it happened.
        enum Break { case manual, confirmed, delayed }
        for kind in [Break.manual, .confirmed, .delayed] {
            for input in [399.0, 400, 401] {
                var clock = Trace(midnight: 400, folder: folder)
                clock.ledger.choose("Task")
                clock.sample(0, 0)
                clock.sample(60, 60)
                if kind == .manual {
                    clock.session.beginRest()
                    clock.sample(60, nil)
                } else {
                    clock.sample(120, 60)
                }
                if kind != .delayed {
                    clock.sample(360, 60)
                    clock.sample(398, 60)
                }
                clock.sample(402, input)
                let name = "\(kind) return \(input)"
                let restEnd = kind == .manual ? 360 : input
                let before = clock.history!.load(clock.origin)
                let after = clock.ledger.today
                let work = 60 + max(0, 400 - input)
                checkReport(before, work: work, rest: min(400, restEnd) - 60, "\(name) before midnight")
                checkReport(after, work: 402 - max(400, input), rest: max(0, restEnd - 400), "\(name) after midnight")
                check(before?.tasks["Task"] == work && after.task == nil && after.tasks.isEmpty, "\(name) task split")
                check(clock.rest == restEnd - 60 && clock.session.elapsed == 402 - input, "\(name) timer")
                if input < 400 {
                    // The brief return can itself be followed by a confirmed break.
                    clock.sample(input + 300, input)
                    checkReport(clock.history!.load(clock.origin), work: 60, rest: restEnd - 60 + 1, "\(name) rollback")
                    checkReport(clock.ledger.today, work: 0, rest: 299, "\(name) next break")
                }
            }
        }
    }

    private static func testSameDayRelaunch(_ folder: URL) {
        var clock = Trace(midnight: 30, folder: folder)
        let history = clock.history!
        let reopen = clock.origin.addingTimeInterval(20)
        func launch(_ data: Data?) -> WorkLedger {
            WorkLedger(data: data, date: reopen, calendar: clock.calendar, history: history)
        }

        clock.ledger.choose("Selected")
        clock.sample(0, 0)
        clock.sample(10, 10)
        let stale = clock.ledger.checkpoint(at: 10, force: true)!
        var normal = launch(stale)
        check(normal.today == clock.ledger.today && !history.hasDays, "A normal launch creates no archive")
        check(normal.checkpoint(at: 0, force: true) == nil, "A normal launch leaves the checkpoint clean")

        clock.ledger.choose("Later")
        clock.sample(40, 40)
        let archived = history.load(reopen)!
        checkReport(archived, work: 30, rest: 0, "Before rewinding to the checkpoint date")
        var restored = launch(stale)
        var expected = archived
        expected.task = "Selected"
        check(restored.today == expected, "Restore all 30 seconds and keep the checkpoint's current task")
        check(history.load(reopen) == archived, "Choosing the archive does not rewrite it")
        let repaired = restored.checkpoint(at: 0, force: true)
        check(repaired.flatMap { try? JSONDecoder().decode(WorkLedger.Day.self, from: $0) } == expected,
              "The next checkpoint replaces the stale copy")
        check(restored.checkpoint(at: 0, force: true) == nil, "Repair the checkpoint only once")

        // Cross midnight again while locked. There is no new input to mask a shorter report.
        var session = FocusSession()
        for t in [0.0, 12] {
            session.advance(to: t, selected: false, inputAt: nil, blocked: true)
            restored.record(session, date: reopen.addingTimeInterval(t), app: nil, blocked: true)
        }
        check(history.load(reopen) == expected, "Second rollover retains all hours, tasks and intervals")
        check(!restored.today.hasActivity && restored.today.task == nil, "The next day starts unassigned")

        history.save(normal.today)
        let longer = try! JSONEncoder().encode(archived)
        var preferred = launch(longer)
        check(preferred.today == archived && preferred.checkpoint(at: 0, force: true) == nil,
              "A longer same-day checkpoint keeps its selection and stays clean")
        check(history.load(reopen) == normal.today, "Choosing the checkpoint leaves the file untouched")
        history.save(archived)
        var unassigned = archived
        unassigned.task = nil
        let equal = try! JSONEncoder().encode(unassigned)
        check(launch(equal).today == unassigned, "An archived task cannot override an explicit unassignment")
        for offset in [-1, 1] {
            var other = WorkLedger.Day(start: clock.calendar.date(byAdding: .day, value: offset, to: archived.start)!)
            other.apps["Editor"] = 5
            other.task = "Other"
            let data = try! JSONEncoder().encode(other)
            check(launch(data).today == unassigned && history.load(other.start) == other,
                  "Keep the adjacent date separate and clear the current task")
        }
        let empty = try! JSONEncoder().encode(WorkLedger.Day(start: archived.start))
        for data in [nil, Data("invalid".utf8), empty] {
            let blank = launch(data)
            check(!blank.today.hasActivity && blank.today.task == nil, "No implicit restore without active data")
        }
        try! preferred.clear()
        let cleared = preferred.checkpoint(at: 1, force: true)
        check(!launch(cleared).today.hasActivity && history.load(reopen) == nil,
              "A same-day relaunch cannot revive explicitly cleared work")
    }

    private static func testClockCorrections(_ folder: URL) {
        for shift in [-15.0, 0, 30] {
            var clock = Trace(midnight: 80, date: .init(year: 2026, month: 12, day: 28), folder: folder)
            clock.sample(0, 0)
            clock.sample(60, 60)
            clock.sample(100, 60)
            clock.sample(360, 60, adjustment: shift)
            checkReport(clock.history!.load(clock.origin), work: 60, rest: 20, "Sunday before \(shift)")
            checkReport(clock.ledger.today, work: 0, rest: 280, "Monday after \(shift)")
            check(clock.readings == [360, 60, 0] && clock.rest == 300, "Independent of wall corrections")
        }

        var clock = Trace()
        clock.sample(0, 0)
        clock.sample(20, 20)
        clock.sample(30, 30, adjustment: -120)
        checkReport(clock.ledger.today, work: 30, rest: 0, "Backwards clock")
        clock = Trace(midnight: 86400 - 60)
        clock.sample(0, 0)
        clock.sample(30, 30, adjustment: -85)
        checkReport(clock.ledger.today, work: 30, rest: 0, "Clock set back to 00:00:05")

        clock = Trace(midnight: 25, folder: folder)
        clock.sample(0, 0)
        clock.sample(50, 50)
        let saved = clock.ledger.checkpoint(at: 50, force: true)!
        let old = WorkLedger(data: saved, date: clock.origin, calendar: clock.calendar, history: clock.history)
        checkReport(old.today, work: 25, rest: 0, "Restart on the previous date")
        checkReport(clock.history!.load(clock.origin.addingTimeInterval(50)), work: 25, rest: 0, "Retain later checkpoint")

        clock = Trace(midnight: 30, folder: folder)
        clock.sample(0, 0)
        clock.sample(10, 10)
        let stale = clock.ledger.checkpoint(at: 10, force: true)!
        clock.sample(40, 40)
        _ = WorkLedger(data: stale, date: clock.origin.addingTimeInterval(40), calendar: clock.calendar,
                       history: clock.history)
        checkReport(clock.history!.load(clock.origin), work: 30, rest: 0, "Archive newer than checkpoint")

        clock = Trace(midnight: 120, folder: folder)
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(119, 60)
        clock.sample(120, 60)
        let reading = clock.history!.load(clock.origin)!
        clock.sample(360, 60)
        let corrected = clock.history!.load(clock.origin)!
        for (archive, checkpoint) in [(reading, corrected), (corrected, reading)] {
            clock.history!.save(archive)
            let reopened = WorkLedger(data: try! JSONEncoder().encode(checkpoint), date: clock.origin,
                                      calendar: clock.calendar, history: clock.history)
            check(reopened.today == corrected, "Same-day recovery prefers confirmed rest at equal coverage")
            check(clock.history!.load(clock.origin) == archive, "Tie resolution is read-only on launch")
            clock.history!.recover(checkpoint)
            checkReport(clock.history!.load(clock.origin), work: 60, rest: 60, "Confirmed break wins a tie")
        }

        // The wall clock crosses midnight twice during one five-minute absence.
        clock = Trace(midnight: 80, folder: folder)
        clock.sample(0, 0)
        clock.sample(60, 60)
        clock.sample(90, 60)
        for t in [120.0, 145, 360] { clock.sample(t, 60, adjustment: -60) }
        checkReport(clock.history!.load(clock.origin), work: 60, rest: 70, "Before midnight twice")
        checkReport(clock.ledger.today, work: 0, rest: 230, "After midnight twice")
        check(clock.rest == 300 && clock.readings == [360, 60, 0], "No duplicated rest on rewind")
    }

    private static func testDateRevisitAndSkippedDays(_ folder: URL) {
        var clock = Trace(midnight: 30, folder: folder)
        clock.sample(0, 0)
        clock.sample(40, 40)
        clock.sample(45, 45, adjustment: -20)
        let moreWork = clock.ledger.checkpoint(at: 45, force: true)!
        _ = WorkLedger(data: moreWork, date: clock.origin.addingTimeInterval(70), calendar: clock.calendar,
                       history: clock.history)
        checkReport(clock.history!.load(clock.origin), work: 35, rest: 0, "More work with an earlier end date")
        try! clock.ledger.clear()
        clock.sample(45, nil, blocked: true, adjustment: -20)
        clock.sample(70, nil, blocked: true)
        checkReport(clock.ledger.today, work: 10, rest: 0, "Preserve the other date on clear")
        clock.sample(75, nil, blocked: true, adjustment: -60)
        check(!clock.ledger.today.hasActivity, "Revisiting a cleared date cannot restore its archive")

        for asleep in [false, true] {
            clock = Trace(midnight: 80, folder: folder)
            clock.sample(0, 0)
            clock.sample(60, 60)
            clock.sample(90, 60)
            clock.sample(360, 60)
            if asleep { clock.sample(360, nil, blocked: true) }
            let returnAt = 360.0 + 2 * 86400
            clock.sample(returnAt, returnAt)
            let second = clock.origin.addingTimeInterval(80)
            let third = second.addingTimeInterval(86400)
            checkReport(clock.history!.load(clock.origin), work: 60, rest: 20, "First day")
            checkReport(clock.history!.load(second), work: 0, rest: asleep ? 280 : 86400, "Second day")
            if asleep { check(clock.history!.load(third) == nil, "No report for a full day asleep") }
            else { checkReport(clock.history!.load(third), work: 0, rest: 86400, "Middle day of an open break") }
            checkReport(clock.ledger.today, work: 0, rest: asleep ? 0 : 280, "Return day")
            check(clock.readings == [asleep ? 360 : returnAt, 60, 0], "Sleep never extends a break")
        }

        for (month, day, hours) in [(3, 9, 23), (11, 2, 25)] {
            clock = Trace(midnight: 80, date: .init(year: 2026, month: month, day: day),
                          zone: "America/New_York", folder: folder)
            for t in [0.0, 60, 90, 360, 400] { clock.sample(t, t == 0 || t == 400 ? t : 60) }
            let prior = clock.history!.load(clock.origin)
            checkReport(prior, work: 60, rest: 20, "\(hours)-hour day")
            check(prior?.hours[hours - 1]?.rest == 20, "Use the final local hour")
            checkReport(clock.ledger.today, work: 0, rest: 400 - 80, "After \(hours)-hour day")
        }
    }
}
