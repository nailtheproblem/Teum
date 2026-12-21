import AppKit

/// A display-only projection between the session's next two activity checks.
struct TimerReadout: Equatable {
    let phase: FocusSession.Phase
    let seconds: Int
    let total: Int

    init(_ session: FocusSession, at now: TimeInterval) {
        if let end = session.countdownEnd {
            phase = .resting
            seconds = Int(ceil(max(0, end - now)))
            total = Int(FocusSession.restLength)
        } else {
            phase = session.phase
            let extra = phase == .measuring ? max(0, now - session.time) : 0
            seconds = Int(session.elapsed + extra)
            total = Int(ceil(session.reminderAt))
        }
    }

    var text: String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }
    var fraction: Double {
        Double(phase == .resting ? total - seconds : seconds) / Double(total)
    }

    // Align to the actual second boundary, including after app switches.
    static func nextChange(_ session: FocusSession, at now: TimeInterval) -> TimeInterval? {
        let anchor: TimeInterval
        if let end = session.countdownEnd { anchor = end }
        else if session.phase == .measuring { anchor = session.time - session.elapsed }
        else { return nil }
        let progress = now - anchor
        return 1 - (progress - floor(progress))
    }
}

final class MiniTimerView: NSView {
    static let size = NSSize(width: 72, height: 26)
    private let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
    private var dragStart: NSPoint?
    private var dragged = false
    var showMenu: (() -> Void)?
    private(set) var readout: TimerReadout?

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        translate()
    }

    func translate() {
        if let readout {
            self.readout = nil
            update(readout)
        }
        setAccessibilityLabel(localized("Teum timer", "Teum 타이머"))
        toolTip = localized("Click to open the menu or drag to move", "클릭하여 메뉴 열기 · 드래그하여 이동")
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    func update(_ value: TimerReadout) {
        guard value != readout else { return }
        readout = value
        let label = value.phase == .resting ? localized("Break remaining", "남은 휴식 시간") : localized("Desk time", "사용 시간")
        setAccessibilityValue(label + " " + value.text)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let value = readout else { return }
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        NSColor(srgbRed: 0.08, green: 0.095, blue: 0.115, alpha: 0.93).setFill()
        pill.fill()
        NSColor.white.withAlphaComponent(0.20).setStroke()
        pill.stroke()

        let running = value.phase == .measuring || value.phase == .resting
        let ink = NSColor.white.withAlphaComponent(running ? 1 : 0.80)
        let accent = value.phase == .resting
            ? NSColor(srgbRed: 1, green: 0.79, blue: 0.37, alpha: 1)
            : NSColor(srgbRed: 0.35, green: 0.91, blue: 0.76, alpha: 1)
        let ring = NSBezierPath(ovalIn: NSRect(x: 8.5, y: 6.5, width: 13, height: 13))
        ring.lineWidth = 1.6
        NSColor.white.withAlphaComponent(0.25).setStroke()
        ring.stroke()
        if value.fraction > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: 15, y: 13), radius: 6.5, startAngle: 90,
                          endAngle: 90 - 360 * value.fraction, clockwise: true)
            arc.lineWidth = 1.8
            arc.lineCapStyle = .round
            (running ? accent : ink).setStroke()
            arc.stroke()
        }
        let hands = NSBezierPath()
        hands.lineWidth = 1.4
        hands.lineCapStyle = .round
        if running {
            hands.move(to: NSPoint(x: 15, y: 16.5))
            hands.line(to: NSPoint(x: 15, y: 13))
            hands.line(to: NSPoint(x: 17.5, y: 11.5))
            accent.setStroke()
        } else {
            for x in [13.5, 16.5] {
                hands.move(to: NSPoint(x: x, y: 15.3))
                hands.line(to: NSPoint(x: x, y: 10.7))
            }
            ink.setStroke()
        }
        hands.stroke()
        let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let text = value.text as NSString
        let size = text.size(withAttributes: style)
        text.draw(at: NSPoint(x: 45 - size.width / 2, y: 13 - size.height / 2), withAttributes: style)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { showMenu?(); return true }
    override func rightMouseDown(with event: NSEvent) { showMenu?() }
    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let panel = window as? MiniTimerPanel else { return }
        let location = event.locationInWindow
        if !dragged && hypot(location.x - start.x, location.y - start.y) < 3 { return }
        dragged = true
        let point = panel.convertPoint(toScreen: location)
        panel.moveTo(NSPoint(x: point.x - start.x, y: point.y - start.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil }
        if dragStart != nil && !dragged { showMenu?() }
    }
}

final class MiniTimerPanel: NSPanel {
    let clock = MiniTimerView()
    private var moved = false

    init(menu: NSMenu) {
        super.init(contentRect: clock.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = clock
        clock.showMenu = { [weak self, weak menu] in
            guard let self, let menu else { return }
            menu.popUp(positioning: nil, at: NSPoint(x: self.clock.bounds.maxX - 278, y: -4), in: self.clock)
        }
        reposition()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func reposition(reset: Bool = false) {
        if reset { moved = false }
        if moved, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) { return }
        guard let screen = NSScreen.screens.first else { return }
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - frame.width - 12, y: top - 8))
        moved = false
    }

    func moveTo(_ point: NSPoint) {
        let center = NSPoint(x: point.x + frame.width / 2, y: point.y + frame.height / 2)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? screen else { return }
        let area = screen.visibleFrame
        let top = min(area.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameOrigin(NSPoint(x: min(max(point.x, area.minX), area.maxX - frame.width).rounded(),
                               y: min(max(point.y, area.minY), top - frame.height).rounded()))
        moved = true
    }
}
