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
        if resting { target.stringValue = localized("left", "남음") }
        else if session.hasReminded { target.stringValue = localized("Extended", "연장 중") }
        else { target.stringValue = "/  \(Int(session.goal / 60))" + localized(" min", "분") }
        fraction = readout.fraction
        color = resting ? .systemOrange : jade
        let icon: NSImage?
        switch readout.phase {
        case .outside:
            detail.stringValue = hasApps ? localized("Waiting for a work app", "업무 앱 실행 대기 중") : localized("Choose a work app", "업무 앱 선택 필요")
            icon = symbol("timer", size: 19)
        case .waiting:
            detail.stringValue = localized("Waiting for activity", "입력 대기 중")
            icon = symbol("timer", size: 19)
        case .measuring:
            if session.hasReminded {
                let left = Int(ceil(max(0, session.reminderAt - session.elapsed)))
                detail.stringValue = String(format: localized("Next reminder in %02d:%02d", "다음 알림까지 %02d:%02d"), left / 60, left % 60)
            } else {
                detail.stringValue = app == nil ? localized("Away from work apps", "다른 앱 사용 중") : localized("Tracking desk time", "사용 시간 측정 중")
            }
            icon = symbol("timer", size: 19)
        case .paused:
            detail.stringValue = localized("Timer paused", "타이머 일시 정지")
            icon = symbol("pause.fill", size: 19)
        case .resting:
            detail.stringValue = session.restEnd == nil
                ? localized("Idle · resumes on input", "입력 시 재개")
                : localized("Resumes after break", "휴식 후 재개")
            icon = Artwork.Icon.coffee.image
        }
        glyph.image = icon
        glyph.contentTintColor = resting ? nil : color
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
    enum Choice { case extend, rest, dismiss }
    let preview: Bool
    var onChoice: ((Choice) -> Void)?

    init(_ prompt: ReminderPrompt, preview: Bool) {
        self.preview = preview
        let footer: CGFloat = preview ? 22 : 0
        super.init(frame: NSRect(x: 0, y: 0, width: 324, height: 116 + footer))
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let icon = NSImageView(frame: NSRect(x: 10, y: 58 + footer, width: 44, height: 44))
        switch prompt.stage {
        case .gentle: icon.image = Artwork.Icon.coffee.image
        case .nudge: icon.image = Artwork.Icon.water.image
        case .firm: icon.image = Artwork.Icon.shoe.image
        case .insistent: icon.image = Artwork.Icon.alarm.image
        }
        icon.setAccessibilityElement(false)
        let emphatic = prompt.stage == .firm || prompt.stage == .insistent
        let heading = label(14, .semibold)
        heading.stringValue = prompt.heading
        heading.frame = NSRect(x: 59, y: 80 + footer, width: 230, height: 20)
        let message = label(12, emphatic ? .medium : .regular, secondary: !emphatic)
        message.stringValue = prompt.message
        message.frame = NSRect(x: 59, y: 58 + footer, width: 250, height: 18)
        let extra = Int(FocusSession.extensionLength / 60)
        let extend = NSButton(title: localized("\(extra) More Minutes", "\(extra)분 연장"), target: self, action: #selector(keepWorking))
        extend.bezelStyle = .rounded
        extend.toolTip = preview ? localized("Preview the next reminder", "다음 알림 미리 보기")
                                 : localized("Next reminder in \(extra) minutes", "\(extra)분 후 다시 알림")
        extend.frame = NSRect(x: 10, y: 10 + footer, width: 152, height: 36)
        let rest = NSButton(title: localized("Take a Break", "휴식 시작"), target: self, action: #selector(beginRest))
        rest.bezelStyle = .rounded
        rest.bezelColor = jade
        rest.frame = NSRect(x: 162, y: 10 + footer, width: 152, height: 36)
        let close = NSButton(image: symbol("xmark", size: 10)!, target: self, action: #selector(dismiss))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.frame = NSRect(x: 292, y: 84 + footer, width: 22, height: 22)
        close.setAccessibilityLabel(localized("Dismiss", "닫기"))
        [icon, heading, message, extend, rest, close].forEach(addSubview)
        if preview {
            let hint = label(11, .regular, secondary: true)
            hint.stringValue = localized("Preview · Click “\(extend.title)” to skip ahead",
                                         "미리 보기 · ‘\(extend.title)’으로 다음 알림 확인")
            hint.alignment = .center
            hint.frame = NSRect(x: 10, y: 10, width: 304, height: 16)
            addSubview(hint)
        }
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
    @objc private func dismiss() { onChoice?(.dismiss) }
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
        let moon = NSImageView(frame: NSRect(x: 10, y: 59, width: 40, height: 40))
        moon.image = Artwork.Icon.moon.image
        moon.setAccessibilityElement(false)
        heading.stringValue = localized("Do Not Disturb suggestion", "방해금지 모드 제안")
        heading.frame = NSRect(x: 54, y: 80, width: 245, height: 20)
        detail.stringValue = reason.detail
        detail.frame = NSRect(x: 54, y: 58, width: 262, height: 18)
        let close = NSButton(title: localized("Dismiss", "닫기"), target: self, action: #selector(dismiss))
        close.bezelStyle = .rounded
        close.frame = NSRect(x: 10, y: 10, width: 116, height: 36)
        enable.title = localized("Turn On for \(minutes) min", "\(minutes)분 동안 켜기")
        enable.setAccessibilityLabel(localized("Turn on Do Not Disturb for \(minutes) minutes", "\(minutes)분 동안 방해금지 모드 켜기"))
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
        enable.title = localized("Turning On…", "켜는 중…")
        onEnable?()
    }

    func showFailure() {
        heading.stringValue = localized("Couldn’t run Teum Focus", "Teum Focus 실행 실패")
        detail.stringValue = localized("Check “Teum Focus” in Shortcuts.", "단축어 앱에서 ‘Teum Focus’를 확인하세요.")
        enable.title = localized("Try Again", "다시 시도")
        enable.setAccessibilityLabel(localized("Retry Do Not Disturb", "방해금지 모드 다시 시도"))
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

    func show(_ prompt: ReminderPrompt, preview: Bool, avoiding mini: NSRect?,
              onChoice: @escaping (ReminderView.Choice) -> Void) {
        if preview, let active = panel?.contentView as? ReminderView, !active.preview { return }
        let card = ReminderView(prompt, preview: preview)
        card.onChoice = { [weak self, weak card] choice in
            guard let self, let card, self.panel?.contentView === card else { return }
            if preview && choice == .extend {
                let minutes = prompt.minutes + Int(FocusSession.extensionLength / 60)
                self.show(prompt.next(at: minutes, after: .extended), preview: true,
                          avoiding: mini, onChoice: onChoice)
            } else {
                self.hide()
                if !preview { onChoice(choice) }
            }
        }
        present(card, avoiding: mini, duration: 12)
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
