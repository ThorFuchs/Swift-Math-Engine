import RhoeMathModel

/// Proposed Presentation+CSS target only. Old Core paths never call this helper.
/// A zero-width strut expresses max(cellDepth, defaultDepth + positiveGap),
/// followed by jot and signed nonpositive gap through mpadded's depth adjustment.
enum CoreW23DisplayGaps {
    struct Failure: Error { let message: String }
    struct Row {
        let strutHeight: String
        let strutDepth: String
        let depthAdjustment: String
        let distance: TableRowDistance?
    }
    struct Plan {
        let rows: [Row]
        let roundedOrigins: [NotationOrigin]
    }
    private struct Rational {
        let n: Int64
        let d: Int64
        init(_ n: Int64, _ d: Int64 = 1) {
            let g = Self.gcd(abs(n), d)
            self.n = n / g; self.d = d / g
        }
        static func gcd(_ x: Int64, _ y: Int64) -> Int64 {
            var a = x, b = y
            while b != 0 { let r = a % b; a = b; b = r }
            return max(1, a)
        }
        func adding(_ other: Self) -> Self {
            // Six-decimal, bounded inputs and pinned unit ratios keep the
            // intermediate integer products inside the Int64 domain.
            let g = Self.gcd(d, other.d)
            return Self(n * (other.d / g) + other.n * (d / g), d * (other.d / g))
        }
        func token(signed: Bool = false) throws -> (String, Bool) {
            if n == 0 { return (signed ? "+0em" : "0em", false) }
            let value = try CoreConvergenceLength.decimal(numerator: UInt64(abs(n)), denominator: UInt64(d))
            return ((n < 0 ? "-" : signed ? "+" : "") + value.token, value.rounded)
        }
    }
    private static func rational(_ length: TableLength) throws -> Rational {
        let value = length.value
        guard value.isFinite, abs(value) <= AuthoringContract.maximumLengthMagnitude else {
            throw Failure(message: "W23 display gap exceeds the finite authored domain")
        }
        let recovered = (value * 1_000_000).rounded(.toNearestOrEven)
        guard Double(Int64(recovered)) / 1_000_000 == value else {
            throw Failure(message: "W23 display gap requires its exact six-decimal authored value")
        }
        let raw = Int64(recovered)
        switch length.unit {
        case .em: return Rational(raw, 1_000_000)
        case .pt: return Rational(raw, 10_000_000)
        case .ex: return Rational(raw * 431, 1_000_000_000)
        case .mu: return Rational(raw, 18_000_000)
        case .mm: return Rational(raw * 7227, 25_400_000_000)
        case .cm: return Rational(raw * 7227, 2_540_000_000)
        case .in: return Rational(raw * 7227, 1_000_000_000)
        case .bp, .px: return Rational(raw * 803, 8_000_000_000)
        case .pc: return Rational(raw * 12, 10_000_000)
        case .dd: return Rational(raw * 1238, 11_570_000_000)
        case .cc: return Rational(raw * 14856, 11_570_000_000)
        case .nd: return Rational(raw * 685, 6_420_000_000)
        case .nc: return Rational(raw * 1370, 1_070_000_000)
        case .sp: return Rational(raw, 655_360_000_000)
        }
    }
    static func plan(rows: [[NodeID]], intent: TableIntent, style: MathStyle, permitsRules: Bool = false) throws -> Plan {
        guard [.display, .text].contains(style),
              [.alignStar, .gatherStar, .alignatStar, .split].contains(intent.environment),
              let authoring = intent.authoring,
              permitsRules || (authoring.horizontalRules.isEmpty && authoring.verticalRules.isEmpty) else {
            throw Failure(message: permitsRules
                ? "W26 row-distance carrier requires a text/display parent and the four declared display environments"
                : "W23 display-gap carrier requires a text/display parent and the four declared rule-free display environments")
        }
        var byRow: [Int: TableRowDistance] = [:]
        for distance in authoring.rowDistances {
            guard distance.row >= 0, distance.row < rows.count,
                  byRow[distance.row] == nil, !distance.origin.spans.isEmpty else {
                throw Failure(message: "W23 display gap requires a unique retained row and original owner provenance")
            }
            byRow[distance.row] = distance
        }
        let baseHeight: Rational
        let baseDepth: Rational
        if let stretch = intent.stretch {
            let recovered = (stretch.value * 1_000_000).rounded(.toNearestOrEven)
            guard recovered > 0, Double(Int64(recovered)) / 1_000_000 == stretch.value else {
                throw Failure(message: "Display gaps require an exactly represented six-decimal arraystretch")
            }
            baseHeight = Rational(Int64(recovered) * 84, 100_000_000)
            baseDepth = Rational(Int64(recovered) * 36, 100_000_000)
        } else { baseHeight = Rational(84, 100); baseDepth = Rational(36, 100) }
        let (heightToken, _) = try baseHeight.token()
        var result: [Row] = [], rounded: [NotationOrigin] = []
        for index in rows.indices {
            let distance = byRow[index]
            let gap = try distance.map { try rational($0.length) } ?? Rational(0)
            let strutDepth = baseDepth.adding(gap.n > 0 ? gap : Rational(0))
            let adjustment = Rational(index + 1 < rows.count ? 3 : 0, 10)
                .adding(gap.n < 0 ? gap : Rational(0))
            guard baseDepth.adding(adjustment).n >= 0 else {
                throw Failure(message: "W23 negative row gap would require depth below zero; no clamped or dropped-gap output is emitted")
            }
            let (depthToken, a) = try strutDepth.token()
            let (adjustmentToken, b) = try adjustment.token(signed: true)
            if a || b, let distance { rounded.append(distance.origin) }
            result.append(.init(strutHeight: heightToken, strutDepth: depthToken, depthAdjustment: adjustmentToken, distance: distance))
        }
        return .init(rows: result, roundedOrigins: rounded)
    }
}

/// W26 Presentation+CSS only. These are logical boundary records, not native
/// line geometry. A repeated boundary is refused instead of losing its records.
enum CoreW26TableRules {
    struct Failure: Error { let message: String }
    struct Plan {
        let horizontal: [Int: TableRuleStyle]
        let vertical: [Int: TableRuleStyle]
        let rowCount: Int
        let columnCount: Int

        func attributes(row: Int, column: Int) -> String {
            var result = ""
            func append(_ side: String, _ style: TableRuleStyle?) {
                if let style { result += " data-rhoe-rule-" + side + "=\"" + style.rawValue + "\"" }
            }
            append("top", horizontal[row])
            if row + 1 == rowCount { append("bottom", horizontal[rowCount]) }
            append("left", vertical[column])
            if column + 1 == columnCount { append("right", vertical[columnCount]) }
            return result
        }
    }

    static func plan(rows: [[NodeID]], intent: TableIntent) throws -> Plan {
        guard let authoring = intent.authoring, !rows.isEmpty,
              !intent.columnAlignments.isEmpty else {
            throw Failure(message: "W26 table-rule carrier requires nonempty retained rows and columns")
        }
        func collect(_ rules: [TableRule], maximum: Int) throws -> [Int: TableRuleStyle] {
            var result: [Int: TableRuleStyle] = [:]
            for rule in rules {
                guard (0...maximum).contains(rule.boundary), !rule.origin.spans.isEmpty else {
                    throw Failure(message: "W26 table rule requires its original on-grid boundary and owner provenance")
                }
                guard result[rule.boundary] == nil else {
                    throw Failure(message: "W26 table-rule policy supports one rule per boundary; repeated rules are retained as unsupported")
                }
                result[rule.boundary] = rule.style
            }
            return result
        }
        let horizontal = try collect(authoring.horizontalRules, maximum: rows.count)
        let vertical = try collect(authoring.verticalRules, maximum: intent.columnAlignments.count)
        let outer = horizontal[0] != nil || horizontal[rows.count] != nil
            || vertical[0] != nil || vertical[intent.columnAlignments.count] != nil
        guard !outer || !authoring.rowDistances.contains(where: { $0.row == rows.count - 1 && $0.length.value < 0 }) else {
            throw Failure(message: "W26 negative trailing row distance with an outer rule requires a separately reviewed frame policy")
        }
        return .init(horizontal: horizontal, vertical: vertical,
                     rowCount: rows.count, columnCount: intent.columnAlignments.count)
    }
}
