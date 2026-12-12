import SwiftMathModel
import SwiftMathFontData

/// F0 only. The historical ordinary-fraction implementation remains frozen.
/// Both the new production branch and portable blank validator use these equations.
enum EmptyFractionGeometry {
    struct Failure: Error {
        let code: Diagnostic.Code
        let message: String
        let spans: [SourceSpan]
    }
    struct Plan {
        let width, padding, up, down, ruleBottom, ruleThickness: Double
        let paintsRule: Bool

        func box(numerator: Box, denominator: Box, node: NodeID) -> Box {
            var result = Box()
            result.width = width + 2 * padding
            result.add(numerator, x: padding + (width - numerator.width) / 2, y: up)
            result.add(denominator, x: padding + (width - denominator.width) / 2, y: -down)
            if paintsRule {
                result.addRule(x: padding, y: ruleBottom, width: width, height: ruleThickness, node: node)
            }
            return result
        }
    }

    static func plan(numerator n: Box, denominator d: Box, style: Style,
                     nominal: Double, bar: Bool, node: NotationNode, settings: LayoutSettings) throws -> Plan {
        func fail(_ code: Diagnostic.Code, _ message: String) -> Failure {
            .init(code: code, message: "F0 fraction node \(node.id.rawValue): " + message, spans: node.origin.spans)
        }
        guard (0...3).contains(style.level), nominal.isFinite, nominal > 0,
              [n.width, n.height, n.depth, d.width, d.height, d.depth].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw fail(.invalidNotation, "invalid finite child/style geometry")
        }
        let em = nominal * style.multiplier
        guard em.isFinite, em > 0 else {
            throw fail(.resourceExhausted, "unrepresentable positive ordinary fraction scale")
        }
        let p = style.parameters
        // genfrac.ts makeLineSpan: at least minRuleThickness; the clearance
        // below scales with the bar's actual thickness (ruleSpacing).
        let rule = bar ? settings.rule(p.rule * em, em: em) : 0
        let axis = p.axis * em
        if bar {
            guard rule.isFinite, rule > 0, rule / 2 > 0,
                  axis + rule / 2 > axis - rule / 2 else {
                throw fail(.resourceExhausted, "unrepresentable positive ordinary fraction rule")
            }
        }
        let clearance = (bar ? rule : p.rule * em) * (style.level == 0 ? (bar ? 3 : 7) : (bar ? 1 : 3))
        var up = (style.level == 0 ? p.num1 : (bar ? p.num2 : p.num3)) * em
        var down = (style.level == 0 ? p.denom1 : p.denom2) * em
        if bar {
            up = max(up, n.depth + axis + rule / 2 + clearance)
            down = max(down, d.height - axis + rule / 2 + clearance)
        } else {
            let adjustment = max(0, (clearance - (up - n.depth - d.height + down)) / 2)
            up += adjustment; down += adjustment
        }
        // buildCommon.makeNullDelimiter: .12em at the base size, whatever the style.
        let width = max(n.width, d.width), padding = 0.12 * nominal
        let bottom = axis - rule / 2
        guard [width, padding, up, down, bottom, width + 2 * padding].allSatisfy(\.isFinite) else {
            throw fail(.invalidNotation, "nonfinite ordinary fraction result")
        }
        if bar && width > 0 && !(padding + width > padding) {
            throw fail(.resourceExhausted, "unrepresentable positive ordinary fraction width")
        }
        return .init(width: width, padding: padding, up: up, down: down,
                     ruleBottom: bottom, ruleThickness: rule, paintsRule: bar && width > 0)
    }
}
