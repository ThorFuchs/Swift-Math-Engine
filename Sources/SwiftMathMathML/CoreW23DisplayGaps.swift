import SwiftMathModel

/// Proposed Presentation+CSS target only. Old Core paths never call this helper.
/// A zero-width strut expresses max(cellDepth, defaultDepth + positiveGap),
/// followed by jot and signed nonpositive gap through mpadded's depth adjustment.
enum CoreW23DisplayGaps {
    struct Failure: Error { let message: String }
    struct Row {
        let strutDepth: String
        let depthAdjustment: String
        let distance: TableRowDistance?
    }
    struct Plan {
        let rows: [Row]
        let roundedOrigins: [NotationOrigin]
        /// Height of the row strut. KaTeX's \\@arstrut: 0.7 x 1.2em x arraystretch.
        var strutHeight = "0.84em"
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
        func multiplied(by other: Self) -> Self { Self(n * other.n, d * other.d) }
        func adding(_ other: Self) -> Self {
            // Six-decimal, 1024-unit input and the closed pt/em/ex ratios bound
            // reduced denominators <=1e9 and intermediate integers below1e15.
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
        // Text and display style: one mu is an eighteenth of the quad.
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
              permitsRules || [.alignStar, .gatherStar, .alignatStar, .split].contains(intent.environment.unnumbered),
              let authoring = intent.authoring,
              permitsRules || (authoring.horizontalRules.isEmpty && authoring.verticalRules.isEmpty) else {
            throw Failure(message: permitsRules
                ? "W26 row-distance carrier requires a text/display parent"
                : "W23 display-gap carrier requires a text/display parent and the four declared rule-free display environments")
        }
        // The W26 policy carries row distances in every table environment, with
        // KaTeX's row model (src/environments/array.ts): rows are at least
        // 0.7 and 0.3 of 1.2em x arraystretch high and deep, and the
        // alignment environments add \jot (3pt) between rows.
        let stretch: Rational = if let authored = intent.arrayStretch {
            Rational(Int64((authored * 10_000).rounded()), 10_000)
        } else {
            switch intent.environment.unnumbered {
            case .smallmatrix, .subarray: Rational(1, 2)
            case .cases, .dcases, .rcases, .drcases: Rational(6, 5)
            default: Rational(1)
            }
        }
        let addsJot = [.aligned, .alignedat, .gathered, .alignStar, .gatherStar, .alignatStar, .split].contains(intent.environment.unnumbered)
        let rowDepth = Rational(36, 100).multiplied(by: stretch)
        let jot = addsJot ? Rational(3, 10) : Rational(0)
        var byRow: [Int: TableRowDistance] = [:]
        for distance in authoring.rowDistances {
            guard distance.row >= 0, distance.row < rows.count,
                  byRow[distance.row] == nil, !distance.origin.spans.isEmpty else {
                throw Failure(message: "W23 display gap requires a unique retained row and original owner provenance")
            }
            byRow[distance.row] = distance
        }
        var result: [Row] = [], rounded: [NotationOrigin] = []
        for index in rows.indices {
            let distance = byRow[index]
            let gap = try distance.map { try rational($0.length) } ?? Rational(0)
            let strutDepth = rowDepth.adding(gap.n > 0 ? gap : Rational(0))
            let adjustment = (index + 1 < rows.count ? jot : Rational(0))
                .adding(gap.n < 0 ? gap : Rational(0))
            guard rowDepth.adding(adjustment).n >= 0 else {
                throw Failure(message: "W23 negative row gap would require depth below zero; no clamped or dropped-gap output is emitted")
            }
            let (depthToken, a) = try strutDepth.token()
            let (adjustmentToken, b) = try adjustment.token(signed: true)
            if a || b, let distance { rounded.append(distance.origin) }
            result.append(.init(strutDepth: depthToken, depthAdjustment: adjustmentToken, distance: distance))
        }
        let (height, _) = try Rational(84, 100).multiplied(by: stretch).token()
        return .init(rows: result, roundedOrigins: rounded, strutHeight: height)
    }
}

/// W26 Presentation+CSS only. These are logical boundary records, not native
/// line geometry. Two solid rules on one boundary (\\hline\\hline, ||) are a
/// double rule; any other repeated boundary is refused instead of losing records.
enum CoreW26TableRules {
    struct Failure: Error { let message: String }
    /// The CSS carrier of one boundary: a TableRuleStyle raw value, or "double".
    typealias Carrier = String
    struct Plan {
        let horizontal: [Int: Carrier]
        let vertical: [Int: Carrier]
        var usesDouble: Bool { horizontal.values.contains("double") || vertical.values.contains("double") }
        let rowCount: Int
        let columnCount: Int

        func attributes(row: Int, column: Int) -> String {
            var result = ""
            func append(_ side: String, _ carrier: Carrier?) {
                if let carrier { result += " data-swiftmath-rule-" + side + "=\"" + carrier + "\"" }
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
        func collect(_ rules: [TableRule], maximum: Int) throws -> [Int: Carrier] {
            var result: [Int: [TableRuleStyle]] = [:]
            for rule in rules {
                guard (0...maximum).contains(rule.boundary), !rule.origin.spans.isEmpty else {
                    throw Failure(message: "W26 table rule requires its original on-grid boundary and owner provenance")
                }
                result[rule.boundary, default: []].append(rule.style)
            }
            return try result.mapValues { styles in
                if styles.count == 1 { return styles[0].rawValue }
                if styles == [.solid, .solid] { return "double" }
                throw Failure(message: "W26 table-rule policy supports one rule per boundary, or two solid rules as a double rule; other repeated rules are retained as unsupported")
            }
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
