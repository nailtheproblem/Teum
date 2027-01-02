import Foundation

func clock(_ date: Date, seconds: Bool = false) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
    let text = String(format: "%02d:%02d", c.hour!, c.minute!)
    return seconds ? text + String(format: ":%02d", c.second!) : text
}

extension WorkLedger.Span {
    var includesGaps: Bool { kind == .work && end.timeIntervalSince(start) - seconds >= 1 }

    func clipped(to range: DateInterval) -> Self {
        guard !includesGaps, end > start,
              let part = DateInterval(start: start, end: end).intersection(with: range),
              part.duration > 0, part.start != start || part.end != end else { return self }
        return Self(kind: kind, start: part.start, end: part.end,
                    seconds: min(seconds, part.duration), task: task, screenLock: screenLock)
    }
}

/// A single snapshot, shared by the timeline and the selected breakdown.
/// Hour indices are offsets from local midnight, not hard-coded hour labels.
struct ActivityDay {
    let start: Date
    let hours: [WorkLedger.Hour]
    let all: WorkLedger.Hour
    let missing: TimeInterval
    let dayRange: DateInterval
    let activeRange: DateInterval
    struct Segment {
        let span: WorkLedger.Span
        let interval: DateInterval
    }
    let segments: [Segment]
    let partialHours: [Int]
    let occupied: [Int]

    init(_ day: WorkLedger.Day, calendar: Calendar = .current) {
        start = day.start
        let end = calendar.date(byAdding: .day, value: 1, to: day.start)!
        dayRange = DateInterval(start: day.start, end: end)
        let count = Int(ceil(end.timeIntervalSince(day.start) / 3600))
        let buckets = day.hours
        hours = (0..<count).map { buckets[$0] ?? WorkLedger.Hour() }
        all = WorkLedger.Hour(apps: day.apps, tasks: day.tasks, rest: hours.reduce(0) { $0 + $1.rest })
        missing = max(0, day.total - hours.reduce(0) { $0 + $1.work })
        occupied = hours.indices.filter { (buckets[$0]?.work ?? 0) + (buckets[$0]?.rest ?? 0) > 0 }
        if let first = occupied.first, let last = occupied.last {
            activeRange = DateInterval(start: day.start.addingTimeInterval(Double(first) * 3600),
                                       end: min(end, day.start.addingTimeInterval(Double(last + 1) * 3600)))
        } else {
            activeRange = dayRange
        }
        // A day keeps more hourly totals than detailed intervals. Mark hours
        // with missing detail rather than assigning those totals a start time.
        var covered = Array(repeating: 0.0, count: count)
        var visible: [Segment] = []
        visible.reserveCapacity(day.spans.count)
        for span in day.spans where span.end > span.start {
            var position = max(0, span.start.timeIntervalSince(day.start))
            let limit = min(dayRange.duration, span.end.timeIntervalSince(day.start))
            // App switches can share a session. Use known hour totals to leave
            // whole uncredited hours blank, keeping the original row for clicks.
            let split = span.includesGaps && missing < 0.5
            if !split {
                visible.append(Segment(span: span, interval: DateInterval(start: span.start, end: span.end)))
            }
            while position < limit {
                let i = Int(position / 3600)
                let next = min(limit, Double(i + 1) * 3600)
                if split, let bucket = buckets[i], bucket.work > 0 {
                    let part = DateInterval(start: day.start.addingTimeInterval(position), duration: next - position)
                    visible.append(Segment(span: span, interval: part))
                }
                covered[i] += next - position
                position = next
            }
        }
        segments = visible
        partialHours = occupied.filter { i in
            guard let bucket = buckets[i] else { return false }
            return bucket.work + bucket.rest > covered[i] + 1
        }
    }

    func interval(_ index: Int) -> DateInterval {
        let hour = start.addingTimeInterval(Double(index) * 3600)
        return DateInterval(start: hour, end: min(dayRange.end, hour.addingTimeInterval(3600)))
    }

    func timeLabel(_ date: Date) -> String { date >= dayRange.end ? "24:00" : clock(date) }

    func range(_ slice: DateInterval) -> String {
        timeLabel(slice.start) + " – " + timeLabel(slice.end)
    }

    func hour(at time: Date) -> Int {
        min(hours.count - 1, max(0, Int(time.timeIntervalSince(start) / 3600)))
    }

    /// Drag endpoints are fractions of the original strip. Unlike a hit test,
    /// the trailing endpoint can be exactly midnight.
    func range(from anchor: Double, to cursor: Double, in scale: DateInterval) -> DateInterval {
        let minutes = max(1, Int((scale.duration / 60).rounded()))
        func offset(_ fraction: Double) -> Int {
            Int((min(1, max(0, fraction)) * Double(minutes)).rounded())
        }
        let a = offset(anchor), b = offset(cursor)
        var lower = min(a, b)
        if a == b && (cursor < anchor || a == minutes) { lower = max(0, lower - 1) }
        let upper = max(lower + 1, max(a, b))
        return DateInterval(start: scale.start.addingTimeInterval(Double(lower * 60)),
                            end: min(scale.end, scale.start.addingTimeInterval(Double(upper * 60))))
    }

    func shifted(_ slice: DateInterval, byHours delta: Int) -> DateInterval {
        let target = slice.start.addingTimeInterval(Double(delta) * 3600)
        let last = dayRange.end.addingTimeInterval(-slice.duration)
        return DateInterval(start: min(last, max(start, target)), duration: slice.duration)
    }

    func span(at time: Date) -> WorkLedger.Span? {
        segments.last { $0.interval.start <= time && time < $0.interval.end }?.span
    }

    func spans(in slice: DateInterval) -> [WorkLedger.Span] {
        var result: [WorkLedger.Span] = []
        // A merged session can have one visible piece per occupied hour.
        for segment in segments where segment.interval.start < slice.end && segment.interval.end > slice.start {
            if result.last != segment.span { result.append(segment.span) }
        }
        return result
    }

    struct Summary {
        var totals = WorkLedger.Hour()
        var estimatedWork = false
        var estimatedRest = false
        var estimatedApps = false
    }

    /// Use the ledger verbatim for full hours. Only the two boundary hours can
    /// require intersections. No activity queries are made by the report.
    func summary(in selection: DateInterval?) -> Summary {
        guard let selection, selection != dayRange else { return Summary(totals: all) }
        var result = Summary()
        for i in occupied {
            let full = interval(i)
            guard let part = full.intersection(with: selection), part.duration > 0 else { continue }
            let hour = hours[i]
            if part == full {
                result.totals.apps.merge(hour.apps, uniquingKeysWith: +)
                result.totals.tasks.merge(hour.tasks, uniquingKeysWith: +)
                result.totals.unattributed += hour.unattributed
                result.totals.rest += hour.rest
                continue
            }
            addPartial(hour, in: full, selected: part, to: &result)
        }
        return result
    }

    // Keep precise intervals intact. Only divide the residual credit where
    // a merged session has gaps or the oldest intervals have been evicted.
    private struct Coverage {
        var precise: TimeInterval = 0
        var selected: TimeInterval = 0
        var uncertain: TimeInterval = 0
        var uncertainSelected: TimeInterval = 0

        mutating func add(_ duration: TimeInterval, overlap: TimeInterval, hasGaps: Bool) {
            if hasGaps {
                uncertain += duration
                uncertainSelected += overlap
            } else {
                precise += duration
                selected += overlap
            }
        }

        func credit(_ total: TimeInterval, fallback: Double, estimated: inout Bool) -> TimeInterval {
            guard total > 0 else { return 0 }
            if precise > 0, abs(total - precise) < 0.5 {
                return selected == precise ? total : min(selected, total)
            }
            if precise > total {
                estimated = true
                return total * selected / precise
            }
            let fraction = uncertain > 0 ? uncertainSelected / uncertain : fallback
            if total > precise && fraction > 0 && fraction < 1 { estimated = true }
            return selected + (total - precise) * fraction
        }
    }

    private func addPartial(_ hour: WorkLedger.Hour, in full: DateInterval, selected: DateInterval,
                            to result: inout Summary) {
        var work: [String?: Coverage] = [:]
        var rest = Coverage()
        var first = full.end
        for segment in segments {
            guard let piece = full.intersection(with: segment.interval), piece.duration > 0 else { continue }
            first = min(first, piece.start)
            let overlap = selected.intersection(with: piece)?.duration ?? 0
            if segment.span.kind == .work {
                let span = segment.span
                if span.includesGaps, span.start == piece.start, span.end == piece.end {
                    // The credit for a session contained in this hour is known,
                    // even when the gap positions inside it are not.
                    let fraction = overlap / piece.duration
                    if fraction > 0 && fraction < 1 { result.estimatedWork = true }
                    work[span.task, default: Coverage()].add(span.seconds, overlap: span.seconds * fraction,
                                                            hasGaps: false)
                } else {
                    work[span.task, default: Coverage()].add(piece.duration, overlap: overlap, hasGaps: span.includesGaps)
                }
            } else {
                rest.add(piece.duration, overlap: overlap, hasGaps: false)
            }
        }
        // Older, discarded intervals can only precede the retained history.
        let prefix = DateInterval(start: full.start, end: first)
        let fraction = prefix.duration > 0
            ? (prefix.intersection(with: selected)?.duration ?? 0) / prefix.duration
            : selected.duration / full.duration
        result.totals.rest += rest.credit(hour.rest, fallback: fraction, estimated: &result.estimatedRest)
        var seconds = (work[nil] ?? Coverage()).credit(hour.unassigned, fallback: fraction,
                                                      estimated: &result.estimatedWork)
        for (task, amount) in hour.tasks {
            let value = (work[task] ?? Coverage()).credit(amount, fallback: fraction, estimated: &result.estimatedWork)
            if value > 0 { result.totals.tasks[task, default: 0] += value }
            seconds += value
        }
        guard seconds > 0, hour.work > 0 else { return }
        // Session timestamps give the task but the ledger stores app shares
        // by hour. A partial share is exact only with one app or all its work.
        let share = min(1, seconds / hour.work)
        if share < 0.999999 && (hour.apps.count > 1 || (hour.unattributed > 0 && !hour.apps.isEmpty)) {
            result.estimatedApps = true
        }
        for (app, amount) in hour.apps { result.totals.apps[app, default: 0] += amount * share }
        result.totals.unattributed += hour.unattributed * share
    }

    func breakdown(_ totals: WorkLedger.Hour, byTask: Bool) -> [Entry] {
        let total = totals.work
        guard total > 0 else { return [] }
        var rows = (byTask ? totals.tasks : totals.apps).compactMap { key, seconds in
            seconds > 0 ? Entry(name: key, seconds: seconds, fraction: seconds / total, unknown: false) : nil
        }
        let other = byTask ? totals.unassigned : totals.unattributed
        if other > 0.0001 {
            rows.append(Entry(name: byTask ? localized("Unassigned", "미지정") : localized("Earlier work without app details", "앱 정보가 없는 이전 업무"),
                              seconds: other, fraction: other / total, unknown: true))
        }
        return rows.sorted {
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    struct Entry {
        let name: String
        let seconds: TimeInterval
        let fraction: Double
        let unknown: Bool
        var percentage: String {
            if fraction < 0.005 { return "<1%" }
            if fraction > 0.995 && fraction < 0.999999 { return ">99%" }
            return "\(Int((fraction * 100).rounded()))%"
        }
    }
}
