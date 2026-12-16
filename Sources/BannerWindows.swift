import AppKit

/// Quartz reports window bounds in global points with a top-left origin.
/// Restrict matches to floating, banner-sized windows belonging to Notification
/// Center near a display's upper right. Exclude its full-size history panel.
final class BannerWindows {
    private var center: NSRunningApplication?

    init(center: NSRunningApplication? = nil) {
        self.center = center
    }

    static func matches(_ frame: CGRect, layer: Int, on screen: CGRect) -> Bool {
        layer > 0 && (240...520).contains(frame.width) && (35...300).contains(frame.height)
            && (-24...90).contains(screen.maxX - frame.maxX)
            && (-10...350).contains(frame.minY - screen.minY)
    }

    func sample() -> Set<UInt32>? {
        if center?.isTerminated != false {
            center = NSRunningApplication.runningApplications(
                withBundleIdentifier: "com.apple.notificationcenterui"
            ).first
        }
        guard let pid = center?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
              ) as? [NSDictionary] else { return nil }
        var ids = Set<UInt32>()
        for window in windows {
            guard window[kCGWindowOwnerPID] as? Int32 == pid,
                  let layer = window[kCGWindowLayer] as? Int, layer > 0,
                  let id = window[kCGWindowNumber] as? UInt32,
                  let bounds = window[kCGWindowBounds] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  let top = NSScreen.screens.first?.frame.maxY else { continue }
            for display in NSScreen.screens {
                var screen = display.frame
                screen.origin.y = top - screen.maxY
                if Self.matches(frame, layer: layer, on: screen) {
                    ids.insert(id)
                    break
                }
            }
        }
        return ids
    }
}
