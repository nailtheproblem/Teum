import Foundation

/// Compact durations shared by the menu, report and interruption summaries.
func durationText(_ interval: TimeInterval) -> String {
    let seconds = Int(interval.rounded())
    if seconds == 0 && interval > 0 { return localized("<1s", "1초 미만") }
    let s = localized("s", "초")
    let m = localized("m", "분")
    if seconds < 60 { return "\(seconds)\(s)" }
    let hours = seconds / 3600
    let minutes = seconds / 60 % 60
    if hours > 0 {
        return "\(hours)" + localized("h", "시간") + (minutes == 0 ? "" : " \(minutes)\(m)")
    }
    return "\(minutes)\(m)" + (seconds % 60 == 0 ? "" : " \(seconds % 60)\(s)")
}
