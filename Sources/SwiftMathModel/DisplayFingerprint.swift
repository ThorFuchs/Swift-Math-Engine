import Foundation

extension DisplayList {
    /// What the list draws, as canonical text: metrics and operations with every
    /// coordinate rounded to 1/1000 point, without node IDs, layout profile or
    /// producer. Two lists with the same fingerprint draw the same picture, so the
    /// golden corpus (Tools/Coverage/golden.py) compares renderings across
    /// internal changes that do not change the output.
    package var drawingFingerprint: String {
        func n(_ v: Double) -> String { String(Int64((v * 1000).rounded())) }
        func p(_ point: MathPoint) -> String { n(point.x.value) + "," + n(point.y.value) }
        func r(_ rect: MathRect) -> String { p(rect.origin) + "," + n(rect.width.value) + "," + n(rect.height.value) }
        var out = ["m " + [metrics.advance, metrics.ascent, metrics.descent, metrics.mathAxis].map { n($0.value) }
            .joined(separator: ",") + " " + r(metrics.inkBounds)]
        for operation in operations {
            switch operation {
            case .pushState: out.append("push")
            case .popState: out.append("pop")
            case .setFillColor(let c): out.append("k \(c.red),\(c.green),\(c.blue),\(c.alpha)")
            case .transform(let t): out.append("t " + [t.a, t.b, t.c, t.d].map(n).joined(separator: ",") + " " + p(t.translation))
            case .clip(let rect): out.append("c " + r(rect))
            case .glyphs(let run):
                out.append("g " + run.font.rawValue + " " + n(run.pointSize.value) + " "
                           + run.glyphs.map { "\($0.glyph.rawValue)@" + p($0.position) }.joined(separator: " "))
            case .fillRule(let rect, _): out.append("r " + r(rect))
            case .fillPath(let elements, _):
                out.append("f " + elements.map { element -> String in
                    switch element {
                    case .move(let a): "M" + p(a)
                    case .line(let a): "L" + p(a)
                    case .cubic(let a, let b, let c): "C" + p(a) + " " + p(b) + " " + p(c)
                    case .close: "Z"
                    }
                }.joined(separator: " "))
            }
        }
        return out.joined(separator: "\n")
    }
}
