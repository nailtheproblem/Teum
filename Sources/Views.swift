import AppKit

private let jade = NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor(srgbRed: 0.30, green: 0.84, blue: 0.72, alpha: 1)
        : NSColor(srgbRed: 0.01, green: 0.49, blue: 0.40, alpha: 1)
}

func symbol(_ name: String, size: CGFloat = 14) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
}

private func label(_ size: CGFloat, _ weight: NSFont.Weight, secondary: Bool = false) -> NSTextField {
    let field = NSTextField(labelWithString: "")
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = secondary ? .secondaryLabelColor : .labelColor
    field.lineBreakMode = .byTruncatingTail
    field.maximumNumberOfLines = 1
    return field
}

final class SummaryView: NSView {
    private let clock = label(25, .medium)
    private let target = label(13, .medium, secondary: true)
    private let detail = label(12, .regular, secondary: true)
    private let glyph = NSImageView()
    private var fraction = 0.0
    private var color = jade

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 278, height: 82))
        glyph.frame = NSRect(x: 30, y: 29, width: 24, height: 24)
        clock.font = .monospacedDigitSystemFont(ofSize: 25, weight: .medium)
        clock.frame = NSRect(x: 82, y: 36, width: 84, height: 32)
        target.frame = NSRect(x: 165, y: 39, width: 100, height: 18)
        detail.frame = NSRect(x: 82, y: 16, width: 187, height: 17)
        [glyph, clock, target, detail].forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    func update(_ session: FocusSession, app: String?, hasApps: Bool) {
        let readout = TimerReadout(session, at: session.time)
        let resting = readout.phase == .resting
        clock.stringValue = readout.text
        let longTime = readout.seconds >= 100 * 60
        clock.frame.size.width = longTime ? 104 : 84
        target.frame.origin.x = longTime ? 187 : 165
        target.stringValue = resting ? "left" : session.hasReminded ? "Extended" : "/  \(Int(session.goal / 60)) min"
        fraction = readout.fraction
        color = resting ? .systemOrange : jade
        let icon: String
        switch readout.phase {
        case .outside:
            detail.stringValue = hasApps ? "Waiting for a work app" : "Choose a work app"
            icon = "timer"
        case .waiting:
            detail.stringValue = "Waiting for activity"
            icon = "timer"
        case .measuring:
            if session.hasReminded {
                let left = Int(ceil(max(0, session.reminderAt - session.elapsed)))
                detail.stringValue = String(format: "Next reminder in %02d:%02d", left / 60, left % 60)
            } else {
                detail.stringValue = app == nil ? "Away from work apps" : "Tracking desk time"
            }
            icon = "timer"
        case .paused:
            detail.stringValue = "Timer paused"
            icon = "pause.fill"
        case .resting:
            detail.stringValue = session.restEnd == nil ? "Idle · resumes on input" : "Resumes after break"
            icon = "cup.and.saucer.fill"
        }
        glyph.image = symbol(icon, size: 19)
        glyph.contentTintColor = color
        setAccessibilityLabel([clock, target, detail].map(\.stringValue).joined(separator: " "))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let center = NSPoint(x: 42, y: 41)
        let ring = NSBezierPath(ovalIn: NSRect(x: 17, y: 16, width: 50, height: 50))
        ring.lineWidth = 4
        color.withAlphaComponent(0.16).setStroke()
        ring.stroke()
        if fraction > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 25, startAngle: 90,
                          endAngle: 90 - 360 * min(fraction, 1), clockwise: true)
            arc.lineWidth = 4
            arc.lineCapStyle = .round
            color.setStroke()
            arc.stroke()
        }
    }
}

/// A short-lived nonactivating banner. It never requests keyboard focus or
/// notification permission. A preview never commits either choice.
final class ReminderView: NSView {
    enum Choice { case extend, rest }
    var onDismiss: (() -> Void)?
    var onChoice: ((Choice) -> Void)?

    init(minutes: Int, preview: Bool) {
        super.init(frame: NSRect(x: 0, y: 0, width: 324, height: 116))
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let cup = NSImageView(frame: NSRect(x: 14, y: 61, width: 36, height: 36))
        cup.image = symbol("cup.and.saucer.fill", size: 23)
        cup.contentTintColor = jade
        let heading = label(14, .semibold)
        heading.stringValue = preview ? "Preview · \(minutes)-minute reminder" : "\(minutes) minutes at your Mac"
        heading.frame = NSRect(x: 59, y: 80, width: 230, height: 20)
        let message = label(12, .regular, secondary: true)
        let extra = Int(FocusSession.extensionLength / 60)
        let pause = Int(FocusSession.restLength / 60)
        message.stringValue = "Stand up and move for \(pause) minutes."
        message.frame = NSRect(x: 59, y: 58, width: 245, height: 18)
        let extend = NSButton(title: "\(extra) More Minutes", target: self, action: #selector(keepWorking))
        extend.bezelStyle = .rounded
        extend.toolTip = "Next reminder in \(extra) minutes"
        extend.frame = NSRect(x: 10, y: 10, width: 152, height: 36)
        let rest = NSButton(title: "Take a Break", target: self, action: #selector(beginRest))
        rest.bezelStyle = .rounded
        rest.bezelColor = jade
        rest.frame = NSRect(x: 162, y: 10, width: 152, height: 36)
        let close = NSButton(image: symbol("xmark", size: 10)!, target: self, action: #selector(dismiss))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.frame = NSRect(x: 292, y: 84, width: 22, height: 22)
        close.setAccessibilityLabel("Dismiss")
        [cup, heading, message, extend, rest, close].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18).stroke()
    }

    @objc private func keepWorking() { onChoice?(.extend) }
    @objc private func beginRest() { onChoice?(.rest) }
    @objc private func dismiss() { onDismiss?() }
}

private final class FocusButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class SuggestionView: NSView {
    var onDismiss: (() -> Void)?
    var onEnable: (() -> Void)?
    private let heading = label(14, .semibold)
    private let detail = label(12, .regular)
    private let enable = FocusButton()

    init(_ reason: FocusReason, minutes: Int) {
        super.init(frame: NSRect(x: 0, y: 0, width: 324, height: 116))
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let moon = NSImageView(frame: NSRect(x: 16, y: 64, width: 30, height: 30))
        moon.image = symbol("moon.fill", size: 20)
        moon.contentTintColor = jade
        heading.stringValue = "Turn on Do Not Disturb?"
        heading.frame = NSRect(x: 54, y: 80, width: 245, height: 20)
        detail.stringValue = reason.detail
        detail.frame = NSRect(x: 54, y: 58, width: 262, height: 18)
        let close = NSButton(title: "Dismiss", target: self, action: #selector(dismiss))
        close.bezelStyle = .rounded
        close.frame = NSRect(x: 10, y: 10, width: 116, height: 36)
        enable.title = "Turn On for \(minutes) min"
        enable.setAccessibilityLabel("Turn on Do Not Disturb for \(minutes) minutes")
        enable.bezelStyle = .rounded
        enable.bezelColor = jade
        enable.target = self
        enable.action = #selector(activate)
        enable.frame = NSRect(x: 126, y: 10, width: 188, height: 36)
        [moon, heading, detail, close, enable].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18).stroke()
    }
    @objc private func dismiss() { onDismiss?() }

    @objc private func activate() {
        guard enable.isEnabled else { return }
        enable.isEnabled = false
        enable.title = "Turning On…"
        onEnable?()
    }

    func showFailure() {
        heading.stringValue = "Couldn’t run Teum Focus"
        detail.stringValue = "Check “Teum Focus” in Shortcuts."
        enable.title = "Try Again"
        enable.setAccessibilityLabel("Retry Do Not Disturb")
        enable.isEnabled = true
    }
}

final class Reminder {
    private var panel: NSPanel?
    private var hideTimer: Timer?
    var isVisible: Bool { panel?.isVisible == true }

    func hideSuggestion() {
        if panel?.contentView is SuggestionView { hide() }
    }

    func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func show(minutes: Int, preview: Bool, avoiding mini: NSRect?,
              onChoice: @escaping (ReminderView.Choice) -> Void) {
        let card = ReminderView(minutes: minutes, preview: preview)
        card.onDismiss = { [weak self] in self?.hide() }
        card.onChoice = { [weak self] choice in
            self?.hide()
            if !preview { onChoice(choice) }
        }
        present(card, avoiding: mini, duration: preview ? 5 : 12)
    }

    func suggestFocus(_ reason: FocusReason, minutes: Int, shortcut: FocusShortcut,
                      avoiding mini: NSRect?, onSuccess: @escaping () -> Void = {}) {
        let card = SuggestionView(reason, minutes: minutes)
        card.onDismiss = { [weak self] in self?.hide() }
        card.onEnable = { [weak self, weak card] in
            guard let self, let card, self.panel?.contentView === card else { return }
            self.hideTimer?.invalidate()
            shortcut.enable(minutes: minutes) { [weak self, weak card] success in
                if success { onSuccess() }
                guard let self, let card, self.panel?.contentView === card else { return }
                if success { self.hide() }
                else {
                    card.showFailure()
                    self.scheduleHide(after: 12)
                }
            }
        }
        present(card, avoiding: mini, duration: 12, belowBanner: reason == .banners)
    }

    private func present(_ card: NSView, avoiding mini: NSRect?, duration: TimeInterval,
                         belowBanner: Bool = false) {
        hide()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        let window = NSPanel(contentRect: card.bounds, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .statusBar
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.contentView = card
        var frame = NSRect(x: area.maxX - card.frame.width - 18, y: area.maxY - card.frame.height - 14,
                           width: card.frame.width, height: card.frame.height)
        if belowBanner { frame.origin.y -= 136 }
        if let mini, frame.insetBy(dx: -8, dy: -8).intersects(mini) {
            frame.origin.y = mini.minY - 8 - frame.height
        }
        window.setFrame(frame, display: false)
        panel = window
        window.orderFrontRegardless()
        scheduleHide(after: duration)
    }

    private func scheduleHide(after duration: TimeInterval) {
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in self?.hide() }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }
}
