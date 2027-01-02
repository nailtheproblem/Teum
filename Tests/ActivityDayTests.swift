import Foundation

extension Tests {
    static func testActivityRanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let zero = calendar.date(from: .init(year: 2027, month: 1, day: 2))!
        let base = zero.addingTimeInterval(8 * 3600)
        func minute(_ offset: Int) -> Date { base.addingTimeInterval(Double(offset) * 60) }
        func slice(_ from: Int, _ to: Int) -> DateInterval {
            DateInterval(start: minute(from), end: minute(to))
        }
        var day = WorkLedger.Day(start: zero)
        func add(_ from: Int, _ to: Int, _ app: String? = nil, task: String? = nil) {
            let seconds = Double((to - from) * 60)
            day.append(.init(kind: app == nil ? .automatic : .work, start: minute(from), end: minute(to),
                             seconds: seconds, task: task), continuing: false, app: app)
            if let app { day.apps[app, default: 0] += seconds }
            if let task { day.tasks[task, default: 0] += seconds }
        }
        add(0, 42, "Editor", task: "Design")
        add(42, 49)
        add(49, 81, "Browser", task: "Design")
        add(81, 86)
        add(86, 110, "Chat")
        add(140, 175, "Editor")
        let data = ActivityDay(day, calendar: calendar)
        let selection = slice(35, 92)
        let range = data.summary(in: selection)
        check(abs(range.totals.work - 45 * 60) < 0.001 && range.totals.rest == 12 * 60, "Clip both boundary hours")
        check(range.totals.tasks == ["Design": 2340] && abs(range.totals.unassigned - 360) < 0.001,
              "Task and unassigned credit follow the intervals")
        check(range.estimatedApps && !range.estimatedWork && !range.estimatedRest, "Distinguish app estimates")
        let complete = data.summary(in: slice(0, 120))
        check(!complete.estimatedApps && complete.totals.apps == ["Editor": 2520, "Browser": 1920, "Chat": 1440],
              "Whole-hour aggregates are exact")
        check(data.summary(in: data.dayRange).totals == data.all, "All-day selection retains day totals")
        let rest = data.summary(in: slice(42, 49))
        check(rest.totals.work == 0 && rest.totals.rest == 420 && !rest.estimatedApps, "Select only a break")
        check(data.spans(in: slice(42, 49)) == [day.spans[1]], "Boundary touch does not overlap")
        check(data.summary(in: slice(110, 140)).totals == WorkLedger.Hour(), "Gaps remain empty")
        check(data.spans(in: slice(110, 140)).isEmpty, "Gaps show no sessions")
        let single = data.summary(in: slice(145, 152))
        check(!single.estimatedApps && single.totals.apps == ["Editor": 420], "One app in a partial hour")
        check(data.range(from: 35.0 / 180, to: 92.0 / 180, in: data.activeRange) == selection, "Forward selection")
        check(data.range(from: 92.0 / 180, to: 35.0 / 180, in: data.activeRange) == selection, "Reverse selection")
        check(data.range(from: -0.2, to: 1.8, in: selection) == selection, "Clamp to the original detail range")
        check(data.range(from: 1, to: 1, in: selection) == slice(91, 92), "Rightmost minute")
        check(data.range(from: 0, to: 0, in: selection) == slice(35, 36), "Leftmost minute")
        check(data.shifted(selection, byHours: 1) == slice(95, 152), "Shift by one hour")
        check(data.shifted(selection, byHours: -40).start == zero, "Shift stops at the start of day")
        let last = data.shifted(selection, byHours: 40)
        check(last.end == data.dayRange.end && last.duration == selection.duration, "Keep width when clamping")

        // Selecting consecutive minutes must conserve work and rest, including
        // unrecorded gaps and intervals crossing an hour boundary.
        var minutes = WorkLedger.Hour()
        for i in 0..<180 {
            let result = data.summary(in: slice(i, i + 1))
            minutes.apps.merge(result.totals.apps, uniquingKeysWith: +)
            minutes.tasks.merge(result.totals.tasks, uniquingKeysWith: +)
            minutes.rest += result.totals.rest
        }
        check(abs(minutes.work - data.all.work) < 0.001 && minutes.rest == data.all.rest, "No duplicate minutes")
        check(minutes.tasks == day.tasks, "Minute breakdown preserves named work")
        for (app, total) in day.apps {
            check(abs((minutes.apps[app] ?? 0) - total) < 0.001, "Preserve hourly app shares")
        }

        day = WorkLedger.Day(start: zero)
        add(0, 10, "Editor")
        day.append(.init(kind: .work, start: minute(130), end: minute(140), seconds: 600, task: nil),
                   continuing: true, app: "Editor")
        day.apps["Editor"]! += 600
        let mixed = ActivityDay(day, calendar: calendar)
        check(mixed.spans(in: slice(5, 139)).count == 1, "Merged session appears once across both hours")
        check(mixed.summary(in: slice(60, 120)).totals == WorkLedger.Hour(), "Ignore a whole missing hour")
        let uncertain = mixed.summary(in: slice(0, 30))
        check(uncertain.estimatedWork && uncertain.totals.work == 300, "Hatched credit is marked approximate")

        // Two merged sessions can have the same wall duration and different
        // amounts of recorded work. Keep each session's own credit.
        day = WorkLedger.Day(start: zero)
        for (from, credited) in [(0, 8), (20, 2)] {
            add(from, from + 1, "Editor")
            let end = from + 10
            let amount = Double((credited - 1) * 60)
            day.append(.init(kind: .work, start: minute(end - credited + 1), end: minute(end),
                             seconds: amount, task: nil), continuing: true, app: "Editor")
            day.apps["Editor"]! += amount
        }
        let merged = ActivityDay(day, calendar: calendar)
        let first = merged.summary(in: slice(0, 10)), second = merged.summary(in: slice(20, 30))
        check(!first.estimatedWork && first.totals.work == 480, "Preserve a fully selected merged session")
        check(!second.estimatedWork && second.totals.work == 120, "Keep separate credit for each merged session")
        let portion = merged.summary(in: slice(20, 25))
        check(portion.estimatedWork && portion.totals.work == 60, "Estimate within one merged session")

        day = WorkLedger.Day(start: zero)
        for i in 0..<260 { add(i, i + 1, i.isMultiple(of: 2) ? "Editor" : nil) }
        let limited = ActivityDay(day, calendar: calendar)
        let earlier = limited.summary(in: slice(0, 10))
        check(earlier.estimatedWork && earlier.estimatedRest && earlier.totals.work == 300 && earlier.totals.rest == 300,
              "Discarded timestamps do not create precise-looking totals")
        let kept = limited.summary(in: slice(68, 70))
        check(!kept.estimatedWork && !kept.estimatedRest && kept.totals.work == 60 && kept.totals.rest == 60,
              "Do not distribute older credit over retained details")

        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        for (month, date, count) in [(3, 8, 23), (11, 1, 25)] {
            let start = calendar.date(from: .init(year: 2026, month: month, day: date))!
            let local = ActivityDay(WorkLedger.Day(start: start), calendar: calendar)
            let hour = local.range(from: 1, to: 1 - 1 / Double(count), in: local.dayRange)
            check(hour == local.interval(count - 1), "Real day length on a clock change")
            check(local.shifted(hour, byHours: 1) == hour, "Stop at the next local midnight")
        }
    }
}
