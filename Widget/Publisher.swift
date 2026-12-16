import Foundation
import WidgetKit

/// Compiled into the optional widget host only. Event driven, no display ticks.
final class WidgetPublisher {
    private let store = TeumSnapshot.store
    private var last: TeumSnapshot?

    func publish(_ session: FocusSession, work: WorkLedger, stopping: Bool = false) {
        guard let store else { return }
        let now = Date()
        let mode: TeumSnapshot.Mode
        var deadline: Date?
        if stopping || session.phase == .outside {
            mode = .waiting
        } else if let end = session.countdownEnd {
            mode = .rest
            deadline = now.addingTimeInterval(end - session.time)
        } else if session.phase == .measuring {
            mode = .movement
            deadline = now.addingTimeInterval(session.reminderAt - session.elapsed)
        } else {
            mode = session.paused ? .paused : .waiting
        }
        let minutes = Int(work.today.total / 60)
        if let last, last.mode == mode, minutes >= last.workMinutes,
           abs((last.deadline?.timeIntervalSince1970 ?? 0) - (deadline?.timeIntervalSince1970 ?? 0)) < 1,
           now.timeIntervalSince(last.captured) < 15 * 60 { return }
        let value = TeumSnapshot(mode: mode, captured: now, deadline: deadline, workMinutes: minutes)
        guard let data = try? JSONEncoder().encode(value) else { return }
        store.set(data, forKey: TeumSnapshot.key)
        last = value
        WidgetCenter.shared.reloadTimelines(ofKind: TeumSnapshot.kind)
    }
}
