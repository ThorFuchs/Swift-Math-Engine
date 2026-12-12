import SwiftMathModel
import SwiftMathFontData

/// Compatibility dimensions only. Inputs/outputs are drawing points, Y-up.
/// Logical extents include invisible outer kerns; ink does not.
enum FeatureGeometry {
    struct Line {
        let bottom, thickness, height, depth: Double
    }
    static func line(above: Bool, height: Double, depth: Double, em: Double, theta: Double) throws -> Line {
        try finite([height, depth, em, theta])
        guard em > 0, theta > 0 else { throw ContractError.limitExceeded("Unrepresentable feature rule scale") }
        return .init(bottom: above ? height + 3 * theta : -depth - 4 * theta,
                     thickness: theta, height: max(0, above ? height + 5 * theta : height),
                     depth: max(0, above ? depth : depth + 5 * theta))
    }

    struct Fraction {
        let numeratorShift, denominatorShift, ruleBottom, ruleThickness, contentWidth: Double
        let numeratorHeight, numeratorDepth: Double
    }
    static func fraction(numerator: Box, denominator: Box, intent: GeneralizedFractionIntent,
                         nominal: Double, style: Style, settings: LayoutSettings) throws -> Fraction {
        let em = nominal * style.multiplier, p = style.parameters
        try finite([nominal, em, numerator.width, numerator.height, numerator.depth,
                    denominator.width, denominator.height, denominator.depth])
        guard nominal > 0, em > 0, numerator.width >= 0, denominator.width >= 0 else {
            throw ContractError.limitExceeded("Invalid finite feature fraction dimensions")
        }
        var theta: Double
        switch intent.thickness {
        case .defaultRule: theta = p.rule * em
        case .none: theta = 0
        case .explicit(let length): theta = intent.thickness.hasBar ? try lengthPoints(length, nominal: nominal, style: style, settings: settings) : 0
        }
        // genfrac.ts makeLineSpan: a bar is at least minRuleThickness thick.
        if intent.thickness.hasBar { theta = settings.rule(theta, em: em) }
        if intent.thickness.hasBar && !(theta > 0) { throw ContractError.limitExceeded("Unrepresentable positive fraction rule") }
        let nh = intent.isContinued ? max(numerator.height, 0.85 * em) : numerator.height
        let nd = intent.isContinued ? max(numerator.depth, 0.35 * em) : numerator.depth
        let clearance = (intent.thickness.hasBar ? theta : p.rule * em)
            * (style.level == 0 ? (intent.thickness.hasBar ? 3 : 7) : (intent.thickness.hasBar ? 1 : 3))
        var up = (style.level == 0 ? p.num1 : (intent.thickness.hasBar ? p.num2 : p.num3)) * em
        var down = (style.level == 0 ? p.denom1 : p.denom2) * em
        if intent.thickness.hasBar {
            up = max(up, nd + p.axis * em + theta / 2 + clearance)
            down = max(down, denominator.height - p.axis * em + theta / 2 + clearance)
        } else {
            let half = max(0, (clearance - (up - nd - denominator.height + down)) / 2)
            up += half; down += half
        }
        try finite([up, down, theta, nh, nd])
        return .init(numeratorShift: up, denominatorShift: down, ruleBottom: p.axis * em - theta / 2,
                     ruleThickness: theta, contentWidth: max(numerator.width, denominator.width),
                     numeratorHeight: nh, numeratorDepth: nd)
    }

    static func style(_ intent: GeneralizedFractionIntent, inherited: Style) -> Style {
        switch intent.style {
        case .inherited: inherited
        case .display: inherited.explicit(.display)
        case .text: inherited.explicit(.text)
        case .script: inherited.explicit(.script)
        case .scriptScript: inherited.explicit(.scriptScript)
        }
    }

    /// Pinned units.ts: em/ex use text options, mu uses the current style quad;
    /// absolute units cancel current sizeMultiplier, then convert once to points.
    /// calculateSize also caps the result at the settings' maxSize ems.
    static func lengthPoints(_ length: FeatureLength, nominal: Double, style: Style, settings: LayoutSettings) throws -> Double {
        try finite([length.value, nominal])
        guard nominal > 0, abs(length.value) <= AuthoringContract.maximumLengthMagnitude else {
            throw ContractError.limitExceeded("Feature dimension bound")
        }
        let factor: Double
        switch length.unit {
        case .em: factor = style.textUnits.parameters.quad * style.textUnits.multiplier
        case .ex: factor = style.textUnits.parameters.xHeight * style.textUnits.multiplier
        case .mu: factor = style.parameters.quad * style.multiplier / 18
        case .pt: factor = 0.1
        case .mm: factor = (7227.0 / 2540) / 10
        case .cm: factor = (7227.0 / 254) / 10
        case .in: factor = 72.27 / 10
        case .bp, .px: factor = (803.0 / 800) / 10
        case .pc: factor = 1.2
        case .dd: factor = (1238.0 / 1157) / 10
        case .cc: factor = (14856.0 / 1157) / 10
        case .nd: factor = (685.0 / 642) / 10
        case .nc: factor = (1370.0 / 107) / 10
        case .sp: factor = (1.0 / 65536) / 10
        }
        let result = length.value * factor * nominal
        guard result.isFinite, length.value == 0 || result != 0 else {
            throw ContractError.limitExceeded("Unrepresentable feature dimension")
        }
        return settings.capped(result, em: nominal * style.multiplier)
    }

    static func finite(_ values: [Double]) throws {
        guard values.allSatisfy(\.isFinite) else { throw ContractError.limitExceeded("Nonfinite feature geometry") }
    }
}

/// One finite source path, with the pin's viewBox/clip mapping made explicit.
/// Coordinates remain portable values. D executes existing clip/fillPath/state.
struct FeaturePathDrawing {
    let name: String
    let scaleX, scaleY, x, top: Double
    let clip: Ink
    private var source: [FeaturePathCommand]? {
        FeaturePathData.paths[name] ?? FeaturePathData.compatibilityStretchPaths[name]
    }
    var elementCount: Int { source?.count ?? 0 }
    func conservativeInk() throws -> Ink? {
        guard let source else { throw ContractError.invalid("Unknown finite feature path") }
        var xs: [Double] = [], ys: [Double] = []
        // Cubic control hull is conservative, not a tight contour calculation.
        // Keep it separate from both the viewBox and the logical advance.
        for item in source {
            let values: [(Double, Double)]
            switch item {
            case .move(let a, let b), .line(let a, let b): values = [(a,b)]
            case .cubic(let a, let b, let c, let d, let e, let f): values = [(a,b),(c,d),(e,f)]
            case .close: values = []
            }
            for (a,b) in values { xs.append(x + a * scaleX); ys.append(top - b * scaleY) }
        }
        guard let left = xs.min(), let right = xs.max(), let bottom = ys.min(), let upper = ys.max() else { return nil }
        try FeatureGeometry.finite([left,right,bottom,upper])
        let bounds = Ink(minX: max(left, clip.minX), minY: max(bottom, clip.minY),
                         maxX: min(right, clip.maxX), maxY: min(upper, clip.maxY))
        return bounds.minX < bounds.maxX && bounds.minY < bounds.maxY ? bounds : nil
    }
    func translated(_ dx: Double, _ dy: Double) -> Self {
        .init(name: name, scaleX: scaleX, scaleY: scaleY, x: x + dx, top: top + dy,
              clip: clip.translated(dx, dy))
    }
    func elements() throws -> [PathElement] {
        guard let source else { throw ContractError.invalid("Unknown finite feature path") }
        guard scaleX.isFinite, scaleY.isFinite, scaleX > 0, scaleY > 0 else {
            throw ContractError.limitExceeded("Unrepresentable finite feature path mapping")
        }
        func p(_ px: Double, _ py: Double) throws -> MathPoint {
            try .init(x: DrawingPoints(x + px * scaleX), y: DrawingPoints(top - py * scaleY))
        }
        return try source.map {
            switch $0 {
            case .move(let x, let y): return .move(try p(x, y))
            case .line(let x, let y): return .line(try p(x, y))
            case .cubic(let a, let b, let c, let d, let x, let y):
                return .cubic(control1: try p(a, b), control2: try p(c, d), end: try p(x, y))
            case .close: return .close
            }
        }
    }
}

struct FeatureWorkBudget {
    private(set) var elements = 0
    private(set) var parts = 0
    mutating func charge(_ paths: [FeaturePathDrawing], limit: Int, enforcePartLimit: Bool = false) throws {
        if enforcePartLimit {
            guard paths.count <= FeatureContract.maximumStretchParts - parts else {
                throw ContractError.limitExceeded("Aggregate feature stretch part budget")
            }
        }
        let maximum = min(limit, FeatureContract.maximumPathElements)
        for path in paths {
            guard path.scaleX.isFinite, path.scaleY.isFinite, path.scaleX > 0, path.scaleY > 0 else {
                throw ContractError.limitExceeded("Unrepresentable feature path scale")
            }
            guard path.elementCount > 0, path.elementCount <= maximum - elements else {
                throw ContractError.limitExceeded("Aggregate feature path element budget")
            }
            elements += path.elementCount
        }
        parts += paths.count
    }
}
