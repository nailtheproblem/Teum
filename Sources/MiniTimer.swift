import AppKit

extension TimerReadout {
    /// Both clocks paint the same two laps on the track they already drew.
    func drawProgress(on ring: NSBezierPath, color: NSColor) {
        let red = overtimeFraction
        func stroke(from start: Double, to end: Double, _ ink: NSColor) {
            guard end > start else { return }
            ink.setStroke()
            if end - start == 1 {
                ring.stroke()
                return
            }
            let bounds = ring.bounds
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2,
                          startAngle: 90 - 360 * start, endAngle: 90 - 360 * end, clockwise: true)
            arc.lineWidth = ring.lineWidth
            arc.lineCapStyle = red > 0 ? .butt : ring.lineCapStyle
            arc.stroke()
        }
        // Leave the covered part out of the mint stroke. Painting its edge
        // twice makes the red half thicker on small, antialiased dials.
        stroke(from: red, to: fraction, color)
        stroke(from: 0, to: red, .systemRed)
    }
}

final class MiniTimerView: NSView, NSViewToolTipOwner {
    static let size = NSSize(width: 72, height: 26)
    private static let mint = NSColor(srgbRed: 0.35, green: 0.91, blue: 0.76, alpha: 1)
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
    private static let compactText = "00:00" as NSString
    private static let compactTextSize = compactText.size(withAttributes: [.font: font])
    private var text = MiniTimerView.compactText
    private var dragStart: NSPoint?
    private var dragged = false
    var showMenu: (() -> Void)?
    private(set) var readout: TimerReadout?

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        addToolTip(bounds, owner: self, userData: nil)
        translate()
    }

    func translate() {
        setAccessibilityLabel(localized("Teum timer", "Teum 타이머"))
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    func update(_ value: TimerReadout) {
        guard value != readout else { return }
        readout = value
        // The digits are monospaced. Only a change in length needs a new measurement.
        let previousLength = text.length
        text = value.text as NSString
        if text.length != previousLength { fitText() }
        needsDisplay = true
    }

    private func fitText() {
        let extra = text.size(withAttributes: [.font: Self.font]).width - Self.compactTextSize.width
        let width = Self.size.width + max(0, ceil(extra))
        if let panel = window as? MiniTimerPanel {
            let oldX = panel.frame.minX
            panel.resizeClock(to: width)
            // Keep the same grab point if the minute rolls over mid-drag.
            dragStart?.x += oldX - panel.frame.minX
        } else {
            setFrameSize(NSSize(width: width, height: Self.size.height))
        }
        removeAllToolTips()
        addToolTip(bounds, owner: self, userData: nil)
    }

    // Only format progress when AppKit requests one. Re-registering a
    // tooltip on every tick can dismiss it while the pointer is still.
    private var readingLabel: String {
        guard let readout else { return "" }
        return readout.phase == .resting ? localized("Break remaining", "남은 휴식 시간") : readout.mode.title(.current)
    }

    private var progressLabel: String {
        guard let readout, readout.phase != .resting else { return "" }
        let progress = localized("Goal progress", "목표 진행도") + " · " + readout.progressText
        return [progress, readout.overtimeText].compactMap { $0 }.joined(separator: " · ")
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag,
              point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
        let action = localized("Click to open the menu or drag to move", "클릭하여 메뉴 열기 · 드래그하여 이동")
        return [readingLabel, progressLabel, action].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    override func accessibilityValue() -> Any? {
        guard let readout else { return nil }
        let summary = progressLabel
        return readingLabel + " " + readout.text + (summary.isEmpty ? "" : ". " + summary)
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
            : Self.mint
        let ring = NSBezierPath(ovalIn: NSRect(x: 8.5, y: 6.5, width: 13, height: 13))
        ring.lineWidth = 1.6
        NSColor.white.withAlphaComponent(0.25).setStroke()
        ring.stroke()
        ring.lineWidth = 1.8
        value.drawProgress(on: ring, color: accent)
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
        // Preserve the compact reading's left edge and baseline at every width.
        let size = Self.compactTextSize
        text.draw(at: NSPoint(x: 45 - size.width / 2, y: bounds.midY - size.height / 2),
                  withAttributes: [.font: Self.font, .foregroundColor: ink])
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
    private var movedEdge: NSRectEdge?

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
        if reset { movedEdge = nil }
        if movedEdge != nil, NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) { return }
        guard let screen = NSScreen.screens.first else { return }
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - frame.width - 12, y: top - 8))
        movedEdge = nil
    }

    fileprivate func resizeClock(to width: CGFloat) {
        var next = frame
        // Keep the default right margin or the edge chosen on the last drag.
        if movedEdge != .minX { next.origin.x = next.maxX - width }
        next.size.width = width
        if let area = screen?.visibleFrame {
            next.origin.x = min(max(next.minX, area.minX), area.maxX - width)
        }
        setFrame(next, display: false)
    }

    func moveTo(_ point: NSPoint) {
        let center = NSPoint(x: point.x + frame.width / 2, y: point.y + frame.height / 2)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? screen else { return }
        let area = screen.visibleFrame
        let top = min(area.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        setFrameOrigin(NSPoint(x: min(max(point.x, area.minX), area.maxX - frame.width).rounded(),
                               y: min(max(point.y, area.minY), top - frame.height).rounded()))
        movedEdge = frame.midX < area.midX ? .minX : .maxX
    }
}
