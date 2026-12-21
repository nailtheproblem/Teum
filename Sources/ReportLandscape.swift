import AppKit

/// The heading and refresh control remain native views above the illustration.
final class ReportLandscape: NSView {
    var evening = false
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    var scene: NSImage? {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return evening || dark ? Artwork.dusk : Artwork.day
    }

    override func draw(_ dirtyRect: NSRect) {
        bounds.clip()
        let navy = NSColor(srgbRed: 0.025, green: 0.105, blue: 0.19, alpha: 1)
        navy.setFill()
        bounds.fill()
        guard let image = scene else { return }
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let source = NSRect(x: (image.size.width - bounds.width / scale) / 2,
                            y: (image.size.height - bounds.height / scale) / 2,
                            width: bounds.width / scale, height: bounds.height / scale)
        image.draw(in: bounds, from: source, operation: .sourceOver, fraction: 1,
                   respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])

        // Shade the two text regions without darkening the train or the water.
        let clear = navy.withAlphaComponent(0)
        NSGradient(colors: [navy.withAlphaComponent(0.12), navy.withAlphaComponent(0.62), clear])?
            .draw(from: .init(x: 0, y: 0), to: .init(x: bounds.width * 0.8, y: 0), options: [])
        NSGradient(starting: navy.withAlphaComponent(0.78), ending: clear)?
            .draw(from: .init(x: 0, y: 0), to: .init(x: 0, y: 76), options: [])
    }
}
