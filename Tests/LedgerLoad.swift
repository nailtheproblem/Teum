import Foundation

@main
struct LedgerLoad {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = Date(timeIntervalSince1970: 0)
        var ledger = WorkLedger(date: date, calendar: calendar)
        var session = FocusSession()
        var timer = TimerHistory()
        let names = ["T3 Code", "Chrome", "Zen", "KakaoTalk"]
        let tasks = ["Development", "Research", "Documentation"]
        var saves = 0
        var maximum = 0
        for i in 0...36000 {
            let t = Double(i)
            let app = names[i % 4]
            let work = app != "KakaoTalk"
            session.advance(to: t, selected: work, inputAt: t,
                            outsideApp: work ? nil : "com.kakao.KakaoTalkMac")
            timer.record(session, inputAt: t, blocked: false)
            ledger.record(session, date: date.addingTimeInterval(t), app: work ? app : nil)
            if i % 600 == 0 { ledger.choose(tasks[(i / 600) % tasks.count]) }
            if let data = ledger.checkpoint(at: t) {
                saves += 1
                maximum = max(maximum, data.count)
            }
        }
        precondition(ledger.today.apps.count == 3 && ledger.today.tasks.count == 3)
        precondition(session.elapsed == 36000 && ledger.today.total == 27000)
        let ring = timer.ring(at: session.time)
        precondition(ring.arcs.count == 1 && ring.desk == 3600 && ring.rest == 0)
        precondition(timer.reading(.elapsed, session: session, at: session.time) == 36000)
        precondition(session.interruptions.current.kakao.seconds == 9000)
        precondition(ledger.today.spans.count == 60 && ledger.today.spans.allSatisfy { $0.seconds == 450 })
        precondition(ledger.today.hours.count == 10 && ledger.today.hours.values.allSatisfy {
            $0.work == 2700 && $0.apps.count == 3 && $0.tasks.count == 3 && $0.rest == 0
        })
        precondition(saves == 120 && maximum < 8192)
        print("10 h simulated, 36,000 switches, 3 apps, 3 tasks, \(saves) periodic checkpoints, peak encoded day: \(maximum) bytes")
        checkAdviceLoad()
    }

    // Alternate quiet work and sustained bursts, with five minutes off per hour.
    // The source is synthetic. Each timestamp is a display tick, not an input read.
    static func checkAdviceLoad() {
        var session = FocusSession()
        var advice = FocusAdvice()
        var samples = 0
        var offers = 0
        for second in 0..<36000 {
            let now = TimeInterval(second)
            let local = second % 3600
            let noisy = (second / 3600).isMultiple(of: 2)
            if local.isMultiple(of: 30) {
                session.advance(to: now, selected: true, inputAt: now)
                if local == 3300 { session.beginRest() }
            }
            let reason = advice.update(at: now, session: session, enabled: true,
                                       watchBanners: true, canPresent: true, previous: nil) {
                precondition(local.isMultiple(of: 2) && local < 2580)
                if noisy { precondition(local <= 8, "Stop scanning immediately after the first offer") }
                samples += 1
                if noisy { return [UInt32(second)] }
                return local % 90 < 8 ? [UInt32(second / 90)] : []
            }
            if let reason {
                precondition(noisy && local == 8 && reason == .banners)
                offers += 1
            }
        }
        precondition(offers == 5 && samples == 5 * (1290 + 5))
        print("10 h simulated, 5 quiet sessions, 5 bursts, \(offers) offers, \(samples) synthetic snapshots")
    }
}
