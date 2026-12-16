import AppKit

/// A small landscape drawn only while the report is on screen. All coordinates
/// are in points on a 608 × 182 canvas, with the horizon near the lower third.
final class ReportLandscape: NSView {
    var evening = false
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        bounds.clip()
        func ink(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        func wash(_ rect: NSRect, _ colors: [Int]) {
            NSGradient(colors: colors.map { ink($0) })!.draw(in: rect, angle: 90)
        }
        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: NSColor) {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius)).fill()
        }
        func shape(_ points: [NSPoint], _ color: NSColor) {
            let path = NSBezierPath()
            path.move(to: points[0])
            for point in points.dropFirst() { path.line(to: point) }
            path.close()
            color.setFill()
            path.fill()
        }
        // Seeded texture: a repaint never changes the stars or the shoreline.
        var seed: UInt32 = 265
        func random() -> CGFloat {
            seed = 1664525 &* seed &+ 1013904223
            return CGFloat(seed >> 8) / 16777216
        }

        let night = evening || effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        wash(bounds, night ? [0x162d45, 0x385470, 0x967e8c, 0xffb689] : [0xc1deda, 0xffecd2, 0xffcf97])
        let sun = NSPoint(x: 445, y: 83)
        let light = ink(night ? 0xffdaab : 0xffaf52)
        NSGradient(starting: light.withAlphaComponent(0.48), ending: light.withAlphaComponent(0))!
            .draw(fromCenter: sun, radius: 10, toCenter: sun, radius: 104, options: [.drawsBeforeStartingLocation])
        if night {
            for _ in 0..<60 {
                let x = 10 + random()*588, y = 4 + random()*91
                if x > 308 || y < 35 { disc(x, y, 0.25 + random()*0.65, ink(0xffebcf, 0.45 + random()*0.5)) }
            }
        }
        disc(sun.x, sun.y, night ? 16 : 22, ink(0xfff3c9))
        for i in 0..<11 {
            let x = 322 + random()*275, y = 48 + random()*54
            let w = 12 + random()*64
            let cloud = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: i % 3 == 0 ? 2 : 1),
                                      xRadius: 1, yRadius: 1)
            ink(0xffefcc, night ? 0.12 : 0.43).setFill()
            cloud.fill()
        }
        for (x,y,r) in [(357.0,74.0,6.0),(374,66,4.4),(384,78,3.2)] {
            let bird = NSBezierPath()
            bird.move(to: .init(x: x-r, y: y-r/2))
            bird.curve(to: .init(x: x, y: y), controlPoint1: .init(x: x-r/3, y: y-r/2),
                       controlPoint2: .init(x: x, y: y))
            bird.curve(to: .init(x: x+r, y: y-r/2), controlPoint1: .init(x: x, y: y),
                       controlPoint2: .init(x: x+r/3, y: y-r/2))
            ink(night ? 0xe8d0c4 : 0x476865).setStroke()
            bird.stroke()
        }
        let hills = night ? [0x736e86,0x46566b,0x283f51,0x112d39] : [0xc4b5a0,0x88aca5,0x497f78,0x1d534f]
        func ridge(_ heights: [CGFloat], _ color: Int) {
            var points = [NSPoint(x: 0, y: 154)]
            for i in 0...304 {
                let location = CGFloat(i) / 304 * CGFloat(heights.count - 1)
                let a = min(Int(location), heights.count - 2)
                let y = heights[a] + (heights[a+1] - heights[a]) * (location - CGFloat(a))
                points.append(NSPoint(x: CGFloat(i*2), y: y + random()*1.6 + sin(CGFloat(i)*0.3)*0.8))
            }
            shape(points + [NSPoint(x: 608, y: 154)], ink(color))
        }
        ridge([134,127,132,118,126,116,103,116,95,110,119,108,99,90,96], hills[0])
        ridge([128,136,125,132,117,126,115,127,121,113,127,120,112,114,95], hills[1])
        ridge([118,128,133,124,136,139,131,137,144,138,130,135,111], hills[2])
        wash(.init(x: 0, y: 142, width: 608, height: 40), night ? [0xb58b87,0x385368] : [0xffdfb6,0x79b5af])
        for _ in 0..<156 {
            let y = random()*40
            let near = random() < 0.4
            let x = near ? sun.x + (random()-0.5)*(22 + y*1.2) : random()*608
            ink(near ? 0xffe1a3 : 0xfff6d7, random()*(near ? 0.73 : 0.35)).setFill()
            NSRect(x: x, y: 142+y, width: random()*14+1, height: random()+0.25).fill()
        }
        let forest = ink(hills[3])
        func pine(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat) {
            forest.setFill()
            NSRect(x: x-0.014*h, y: y-h*0.8, width: 0.028*h, height: h*0.82).fill()
            for n in 0...4 {
                let w = (0.065 + CGFloat(n)*0.025)*h, top = y-h+CGFloat(n)*0.138*h
                shape([.init(x:x,y:top),.init(x:x-w,y:top+h*0.34),.init(x:x+w,y:top+h*0.34)], forest)
            }
        }
        func shore(_ points: [NSPoint], pines: Int) {
            shape(points, forest)
            for _ in 0..<pines {
                let a = points[0], b = points[1], f = random()
                let x = a.x + f*(b.x-a.x), y = a.y + f*(b.y-a.y)
                pine(x,y+1,(1-f)*(8 + random()*(x < 300 ? 24 : 36))+3)
            }
        }
        shore([.init(x:0,y:139),.init(x:248,y:160),.init(x:0,y:163)], pines: 60)
        shore([.init(x:608,y:125),.init(x:483,y:154),.init(x:608,y:159)], pines: 36)
        // A lit cabin on the far bank.
        ink(0x7f4736).setFill()
        NSRect(x: 508, y: 138, width: 23, height: 11).fill()
        shape([.init(x:504,y:139),.init(x:512,y:129),.init(x:526,y:129),.init(x:535,y:139)], forest)
        ink(0xffcb70).setFill()
        for x in [511,517,525] { NSRect(x:x, y:141, width:3, height:4).fill() }
        pine(548, 144, 56)
        pine(56, 149, 36)
    }
}
