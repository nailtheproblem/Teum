import SwiftUI
import WidgetKit

struct MovementEntry: TimelineEntry {
    let date: Date
    let snapshot: TeumSnapshot?
}

struct MovementProvider: TimelineProvider {
    func placeholder(in context: Context) -> MovementEntry {
        let now = Date()
        return MovementEntry(date: now, snapshot: TeumSnapshot(mode: .movement, captured: now,
                             deadline: now.addingTimeInterval(895), workMinutes: 30))
    }

    func getSnapshot(in context: Context, completion: @escaping (MovementEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : MovementEntry(date: .now, snapshot: TeumSnapshot.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MovementEntry>) -> Void) {
        let now = Date()
        let state = TeumSnapshot.read()
        var entries = [MovementEntry(date: now, snapshot: state)]
        if let end = state?.deadline, end > now { entries.append(MovementEntry(date: end, snapshot: state)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

struct MovementFace: View {
    let entry: MovementEntry

    var body: some View {
        let data = entry.snapshot
        let resting = data?.mode == .rest
        VStack(alignment: .leading, spacing: 9) {
            Label(resting ? "Break" : "Move Reminder", systemImage: resting ? "cup.and.saucer.fill" : "figure.walk")
                .font(.subheadline.weight(.medium))
            if let deadline = data?.deadline, entry.date < deadline {
                Text(timerInterval: entry.date...deadline, countsDown: true)
                    .font(.system(size: 33, weight: .semibold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.65)
            } else {
                Text(data?.mode == .paused ? "Paused" : "Waiting")
                    .font(.title3.weight(.medium))
            }
            Spacer(minLength: 0)
            if let data, Calendar.current.isDate(data.captured, inSameDayAs: entry.date) {
                Text("Work today · \(data.workMinutes) min").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct TeumWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TeumSnapshot.kind, provider: MovementProvider()) { entry in
            MovementFace(entry: entry)
        }
        .configurationDisplayName("Teum")
        .description("Time until the next movement reminder and today’s work total.")
        .supportedFamilies([.systemSmall])
    }
}
