import SwiftMathModel

/// W19 logical serialization only. No native coordinate, font metric or TeX
/// reparsing participates. The exact six-decimal authored lattice is recovered
/// only when dividing the recovered integer reproduces the stored value.
enum CoreConvergenceLength {
    struct Result: Equatable { let token: String; let rounded: Bool }
    struct Failure: Error { let message: String }

    static func serialize(_ length: FeatureLength, style: MathStyle) throws -> Result {
        let value = length.value
        guard value.isFinite, value > 0, value <= 1_000_000 else {
            throw Failure(message: "Positive fraction length is outside the finite W19 numeric domain")
        }
        let recovered = (value * 1_000_000).rounded(.toNearestOrEven)
        guard recovered > 0, Double(UInt64(recovered)) / 1_000_000 == value else {
            throw Failure(message: "Fraction length has no exact admitted six-decimal authored representation")
        }
        var numerator = UInt64(recovered), denominator: UInt64 = 1_000_000
        let localTen: UInt64 = style == .script ? 7 : style == .scriptScript ? 5 : 10
        let ratio: (UInt64, UInt64)
        switch length.unit {
        case .em: ratio = (10, localTen)
        case .ex: ratio = (431, 100 * localTen)
        case .mu:
            ratio = style == .script ? (1171, 18_000)
                : style == .scriptScript ? (184, 2250) : (1, 18)
        case .pt: ratio = (1, localTen)
        case .mm: ratio = (7227, 2540 * localTen)
        case .cm: ratio = (7227, 254 * localTen)
        case .in: ratio = (7227, 100 * localTen)
        case .bp, .px: ratio = (803, 800 * localTen)
        case .pc: ratio = (12, localTen)
        case .dd: ratio = (1238, 1157 * localTen)
        case .cc: ratio = (14856, 1157 * localTen)
        case .nd: ratio = (685, 642 * localTen)
        case .nc: ratio = (1370, 107 * localTen)
        case .sp: ratio = (1, 65536 * localTen)
        }
        let initial = gcd(numerator, denominator)
        numerator /= initial; denominator /= initial
        let a = gcd(numerator, ratio.1), b = gcd(ratio.0, denominator)
        let n = (numerator / a).multipliedReportingOverflow(by: ratio.0 / b)
        let d = (denominator / b).multipliedReportingOverflow(by: ratio.1 / a)
        guard !n.overflow, !d.overflow else {
            throw Failure(message: "W19 logical rational conversion exceeds its integer work bound")
        }
        return try decimal(numerator: n.partialValue, denominator: d.partialValue)
    }

    /// Integer long division avoids a binary-float or locale/exponent formatter.
    /// Full-width remainder multiplication is bounded to exactly eighteen steps.
    static func decimal(numerator: UInt64, denominator: UInt64) throws -> Result {
        guard numerator > 0, denominator > 0 else { throw Failure(message: "W19 rational must be positive") }
        var whole = numerator / denominator, remainder = numerator % denominator
        guard whole < 1_000_000_000 else { throw Failure(message: "W19 em value exceeds the finite output domain") }
        var digits: [UInt8] = []
        for _ in 0..<18 {
            let division = denominator.dividingFullWidth(remainder.multipliedFullWidth(by: 10))
            digits.append(UInt8(division.quotient)); remainder = division.remainder
        }
        let rounded = remainder != 0
        if remainder > denominator - remainder
            || (remainder == denominator - remainder && !digits[17].isMultiple(of: 2)) {
            var index = digits.count
            while index > 0 {
                index -= 1
                if digits[index] < 9 { digits[index] += 1; break }
                digits[index] = 0
                if index == 0 { whole += 1 }
            }
        }
        guard whole < 1_000_000_000 else { throw Failure(message: "W19 rounded em value exceeds the finite output domain") }
        while digits.last == 0 { digits.removeLast() }
        guard whole != 0 || !digits.isEmpty else { throw Failure(message: "Positive W19 em value would underflow to zero") }
        let fraction = digits.isEmpty ? "" : "." + String(decoding: digits.map { $0 + 48 }, as: UTF8.self)
        let token = String(whole) + fraction + "em"
        guard token.utf8.count <= 30 else { throw Failure(message: "W19 numeric token bound exceeded") }
        return Result(token: token, rounded: rounded)
    }

    private static func gcd(_ x: UInt64, _ y: UInt64) -> UInt64 {
        var a = x, b = y
        while b != 0 { let r = a % b; a = b; b = r }
        return a
    }
}
