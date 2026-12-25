#if os(iOS)
import UIKit

/// The tab bar's own symbols, drawn in code on a 28 x 28 field.
@MainActor extension TabSymbol {
    enum Style { case line, fill, color }

    private static var cache: [String: UIImage] = [:]

    /// A template for line and fill (the bar colors it), its own colors otherwise.
    func image(_ style: Style, size: CGFloat = 28) -> UIImage {
        let key = "\(self)\(style)\(size)"
        if let image = Self.cache[key] { return image }
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { r in
            r.cgContext.scaleBy(x: size / 28, y: size / 28)
            draw(style, r.cgContext)
        }.withRenderingMode(style == .color ? .alwaysOriginal : .alwaysTemplate)
        Self.cache[key] = image
        return image
    }

    private func draw(_ style: Style, _ c: CGContext) {
        let ink = UIColor(white: 0.12, alpha: 1)
        func fill(_ p: UIBezierPath, _ color: UIColor = .black) { color.setFill(); p.fill() }
        func stroke(_ p: UIBezierPath, _ w: CGFloat = 2, _ color: UIColor = .black) {
            p.lineWidth = w; p.lineCapStyle = .round; p.lineJoinStyle = .round; color.setStroke(); p.stroke()
        }
        /// Cuts a shape out of what is there.
        func cut(_ body: () -> Void) { c.setBlendMode(.clear); body(); c.setBlendMode(.normal) }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> UIBezierPath { UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> UIBezierPath { UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r) }
        func line(_ a: CGPoint, _ b: CGPoint) -> UIBezierPath { let p = UIBezierPath(); p.move(to: a); p.addLine(to: b); return p }
        func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> UIBezierPath {
            let p = UIBezierPath(), m = CGPoint(x: x, y: y)
            p.move(to: CGPoint(x: x, y: y - r))
            for (dx, dy) in [(r, 0), (0, r), (-r, 0), (0, -r)] as [(CGFloat, CGFloat)] {
                p.addQuadCurve(to: CGPoint(x: x + dx, y: y + dy), controlPoint: CGPoint(x: m.x + dx * 0.12, y: m.y + dy * 0.12))
            }
            p.close(); return p
        }

        switch self {
        case .ball, .great, .ultra, .master:
            let body = circle(14, 14, 11.5)
            switch style {
            case .line:
                stroke(body)
                stroke(line(CGPoint(x: 2.5, y: 14), CGPoint(x: 9.5, y: 14))); stroke(line(CGPoint(x: 18.5, y: 14), CGPoint(x: 25.5, y: 14)))
                stroke(circle(14, 14, 4))
                marks(.black, line: true, stroke: stroke, fill: fill)
            case .fill:
                fill(circle(14, 14, 12.5))
                cut { fill(rect(0, 12.8, 28, 2.4, 0)); fill(circle(14, 14, 5.4)); marks(.black, line: true, stroke: stroke, fill: fill) }
                fill(circle(14, 14, 3.4))
            case .color:
                let top: UIColor = switch self {
                case .great: UIColor(red: 0.16, green: 0.47, blue: 0.9, alpha: 1)
                case .ultra: UIColor(white: 0.22, alpha: 1)
                case .master: UIColor(red: 0.48, green: 0.25, blue: 0.75, alpha: 1)
                default: UIColor(red: 0.93, green: 0.2, blue: 0.2, alpha: 1)
                }
                c.saveGState(); body.addClip()
                fill(rect(0, 14, 28, 14, 0), .white); fill(rect(0, 0, 28, 14, 0), top)
                marks(self == .ultra ? UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1) : self == .great ? .systemRed : UIColor(red: 0.95, green: 0.45, blue: 0.75, alpha: 1),
                      line: false, stroke: stroke, fill: fill)
                fill(rect(0, 12.7, 28, 2.6, 0), ink); c.restoreGState()
                stroke(body, 1.6, ink); fill(circle(14, 14, 4.6), ink); fill(circle(14, 14, 2.9), .white)
            }
        case .dex:
            let body = rect(4.5, 2.5, 19, 23, 4)
            if style == .line {
                stroke(body); stroke(circle(10, 8.4, 2.5), 1.8); fill(circle(15.8, 7.4, 1.1)); fill(circle(19.4, 7.4, 1.1)); stroke(rect(8.5, 14.2, 11, 7, 1.6), 1.8)
            } else {
                fill(rect(3.5, 1.5, 21, 25, 4.8), style == .color ? UIColor(red: 0.88, green: 0.16, blue: 0.2, alpha: 1) : .black)
                if style == .color {
                    fill(circle(9.8, 8, 3.8), .white); fill(circle(9.8, 8, 2.9), UIColor(red: 0.25, green: 0.7, blue: 1, alpha: 1)); fill(circle(8.9, 7, 0.9), .white)
                    fill(circle(16, 6.6, 1.2), .systemYellow); fill(circle(19.8, 6.6, 1.2), .systemGreen)
                    fill(rect(7.5, 14, 13, 8.6, 1.8), .white); fill(rect(9, 15.4, 10, 5.8, 1), ink)
                } else {
                    cut { fill(circle(9.8, 8, 3)); fill(circle(16, 6.8, 1.2)); fill(circle(19.8, 6.8, 1.2)); fill(rect(7.8, 14.2, 12.4, 8, 1.8)) }
                }
            }
        case .sparkles:
            let gold = UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1), shapes = [star(11.5, 15.5, 10.5), star(22, 6.6, 5), star(23, 22.4, 3.6)]
            for (i, s) in shapes.enumerated() {
                if style == .line && i == 0 { stroke(s, 1.9) } else { fill(s, style == .color ? gold : .black) }
            }
        case .target:
            let color: UIColor = style == .color ? .systemRed : .black
            stroke(circle(14, 14, 8.8), style == .line ? 2 : 2.8, color)
            for (a, b) in [((14, 1.8), (14, 7)), ((14, 21), (14, 26.2)), ((1.8, 14), (7, 14)), ((21, 14), (26.2, 14))] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] {
                stroke(line(CGPoint(x: a.0, y: a.1), CGPoint(x: b.0, y: b.1)), style == .line ? 2 : 2.8, color)
            }
            fill(star(14, 14, style == .line ? 4.4 : 5.6), style == .color ? UIColor(red: 1, green: 0.8, blue: 0.1, alpha: 1) : .black)
        case .egg:
            let p = UIBezierPath(); p.move(to: CGPoint(x: 14, y: 2.5))
            p.addCurve(to: CGPoint(x: 14, y: 25.5), controlPoint1: CGPoint(x: 23, y: 4), controlPoint2: CGPoint(x: 28, y: 25.5))
            p.addCurve(to: CGPoint(x: 14, y: 2.5), controlPoint1: CGPoint(x: 0, y: 25.5), controlPoint2: CGPoint(x: 5, y: 4)); p.close()
            let spots = [circle(10.4, 11.6, 2.3), circle(17.6, 15.4, 2.8), circle(10.6, 20, 1.9)]
            switch style {
            case .line: stroke(p); spots.forEach { stroke($0, 1.6) }
            case .fill: fill(p); stroke(p); cut { spots.forEach { fill($0) } }
            case .color:
                fill(p, UIColor(red: 1, green: 0.96, blue: 0.85, alpha: 1)); spots.forEach { fill($0, UIColor(red: 0.35, green: 0.75, blue: 0.4, alpha: 1)) }; stroke(p, 1.4, ink)
            }
        case .grass:
            let green = UIColor(red: 0.25, green: 0.75, blue: 0.3, alpha: 1), dark = UIColor(red: 0.1, green: 0.5, blue: 0.22, alpha: 1)
            func blade(_ x0: CGFloat, _ tip: CGPoint, _ x1: CGFloat) -> UIBezierPath {
                let p = UIBezierPath(); p.move(to: CGPoint(x: x0, y: 25)); p.addQuadCurve(to: tip, controlPoint: CGPoint(x: x0, y: 13))
                p.addQuadCurve(to: CGPoint(x: x1, y: 25), controlPoint: CGPoint(x: x1, y: 15)); p.close(); return p
            }
            let back = [blade(5, CGPoint(x: 1.8, y: 9), 11), blade(17, CGPoint(x: 26.2, y: 9), 23)], front = blade(10, CGPoint(x: 14, y: 2.5), 18)
            switch style {
            case .line: back.forEach { stroke($0, 1.9) }; cut { fill(front) }; stroke(front, 1.9)
            case .fill: back.forEach { fill($0) }; cut { stroke(front, 2.4); }; fill(front)
            case .color: back.forEach { fill($0, dark) }; fill(front, green)
            }
        case .box:
            let blue = UIColor(red: 0.3, green: 0.65, blue: 0.95, alpha: 1)
            let cells = (0..<9).map { rect(6.6 + CGFloat($0 % 3) * 5.3, 6.6 + CGFloat($0 / 3) * 5.3, 4.2, 4.2, 1.2) }
            switch style {
            case .line: stroke(rect(3, 3, 22, 22, 5)); cells.forEach { fill($0) }
            case .fill: fill(rect(2, 2, 24, 24, 6)); cut { cells.forEach { fill($0) } }
            case .color:
                fill(rect(2, 2, 24, 24, 6), blue)
                for (i, p) in cells.enumerated() { fill(p, i == 4 ? .systemYellow : i % 2 == 0 ? .white : UIColor(white: 1, alpha: 0.45)) }
            }
        case .badge:
            func gon(_ r: CGFloat) -> UIBezierPath {
                let p = UIBezierPath()
                for i in 0..<8 { let a = CGFloat(i) * .pi / 4 + .pi / 8, q = CGPoint(x: 14 + cos(a) * r, y: 14 + sin(a) * r); i == 0 ? p.move(to: q) : p.addLine(to: q) }
                p.close(); return p
            }
            switch style {
            case .line: stroke(gon(11.8)); stroke(gon(5.4), 1.8)
            case .fill: fill(gon(13)); cut { stroke(gon(6.4), 2) }
            case .color:
                fill(gon(13), UIColor(red: 0.8, green: 0.55, blue: 0.1, alpha: 1)); fill(gon(11), UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1)); fill(gon(6), UIColor(red: 1, green: 0.95, blue: 0.7, alpha: 1))
            }
        case .chart:
            let bars = [rect(3, 14, 5.6, 11, 1.8), rect(11.2, 8, 5.6, 17, 1.8), rect(19.4, 3, 5.6, 22, 1.8)]
            for (b, color) in zip(bars, [UIColor.systemGreen, .systemYellow, .systemRed]) { style == .line ? stroke(b, 1.9) : fill(b, style == .color ? color : .black) }
        case .team:
            for (i, p) in [CGPoint(x: 14, y: 7), CGPoint(x: 7, y: 19.6), CGPoint(x: 21, y: 19.6)].enumerated() {
                let b = circle(p.x, p.y, 5.6)
                if style == .line { stroke(b, 1.8); fill(circle(p.x, p.y, 1.7)); continue }
                c.saveGState(); b.addClip()
                if style == .color { fill(b, .white); fill(rect(p.x - 6, p.y - 6, 12, 6, 0), [UIColor.systemRed, .systemBlue, .systemPurple][i]) } else { fill(b) }
                c.restoreGState()
                if style == .color { stroke(b, 1.2, ink); stroke(line(CGPoint(x: p.x - 5, y: p.y), CGPoint(x: p.x + 5, y: p.y)), 1.2, ink); fill(circle(p.x, p.y, 1.8), ink) } else {
                    cut { fill(rect(p.x - 6, p.y - 0.7, 12, 1.4, 0)); fill(circle(p.x, p.y, 2.4)) }; fill(circle(p.x, p.y, 1.3))
                }
            }
        }
    }

    /// What tells the balls apart, on the upper half.
    private func marks(_ color: UIColor, line: Bool, stroke: (UIBezierPath, CGFloat, UIColor) -> Void, fill: (UIBezierPath, UIColor) -> Void) {
        func arc(_ a: CGPoint, _ b: CGPoint, _ m: CGPoint) -> UIBezierPath { let p = UIBezierPath(); p.move(to: a); p.addQuadCurve(to: b, controlPoint: m); return p }
        let w: CGFloat = line ? 1.8 : 3
        switch self {
        case .great:
            stroke(arc(CGPoint(x: 7, y: 4.6), CGPoint(x: 9.6, y: 9.4), CGPoint(x: 9.4, y: 6.4)), w, color); stroke(arc(CGPoint(x: 21, y: 4.6), CGPoint(x: 18.4, y: 9.4), CGPoint(x: 18.6, y: 6.4)), w, color)
        case .ultra:
            stroke(arc(CGPoint(x: 10, y: 3), CGPoint(x: 9.4, y: 9), CGPoint(x: 10, y: 6)), w, color); stroke(arc(CGPoint(x: 18, y: 3), CGPoint(x: 18.6, y: 9), CGPoint(x: 18, y: 6)), w, color)
        case .master:
            for x in [7.8, 20.2] as [CGFloat] { fill(UIBezierPath(ovalIn: CGRect(x: x - 2, y: 6, width: 4, height: 4)), color) }
        default: break
        }
    }
}
#endif
