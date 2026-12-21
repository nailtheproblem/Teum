import AppKit

enum Artwork {
    static let day = load("day")
    static let dusk = load("dusk")

    private static func load(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Artwork")
            .flatMap(NSImage.init(contentsOf:))
    }

    // The transparent sheet is four columns by two rows, read from the top left.
    enum Icon: Int, CaseIterable {
        case coffee, water, shoe, alarm
        case moon, pencil, mountain, chart

        private static let images: [NSImage?] = {
            guard let sheet = Artwork.load("icons")?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { return Array(repeating: nil, count: allCases.count) }
            let side = CGFloat(sheet.width) / 4
            return allCases.map { icon in
                let tile = CGRect(x: CGFloat(icon.rawValue % 4) * side, y: CGFloat(icon.rawValue / 4) * side,
                                  width: side, height: side)
                guard let pixels = sheet.cropping(to: tile.insetBy(dx: side * 0.04, dy: side * 0.04)) else { return nil }
                return NSImage(cgImage: pixels, size: NSSize(width: 48, height: 48))
            }
        }()

        var image: NSImage? { Self.images[rawValue] }
    }
}
