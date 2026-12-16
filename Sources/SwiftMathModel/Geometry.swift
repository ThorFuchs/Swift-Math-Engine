import Foundation

/// A unit of length, used as the type parameter of ``Measure``.
public protocol MathUnit: Sendable {}
/// Points of 1/72 inch, the unit of native drawing.
public enum DrawingPointUnit: MathUnit {}
package enum EmUnit: MathUnit {}
package enum FontDesignUnit: MathUnit {}

/// A finite length in the unit `Unit`. The unit is part of the type, so that
/// lengths in different units cannot be mixed by mistake.
public struct Measure<Unit: MathUnit>: Codable, Hashable, Sendable {
    /// The length as a number of units.
    public let value: Double
    /// A length; throws for an infinite or NaN value.
    package init(_ value: Double) throws {
        guard value.isFinite else { throw ContractError.invalid("Nonfinite dimension") }
        self.value = value
    }
    private init(zero: ()) { value = 0 }
    /// A length of zero.
    public static var zero: Self { Self(zero: ()) }
    /// Decodes a length from a number.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError.dataCorrupted` for an infinite or NaN value.
    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(Double.self)
        self = try decoding(decoder) { try Self(value) }
    }
    /// Encodes the length as a number.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
/// A length in points.
public typealias DrawingPoints = Measure<DrawingPointUnit>
package typealias EmLength = Measure<EmUnit>
package typealias FontDesignUnits = Measure<FontDesignUnit>

/// A point relative to the start of a formula's baseline, with y pointing up.
public struct MathPoint: Codable, Hashable, Sendable {
    /// The distance to the right of the baseline's start.
    public let x: DrawingPoints
    /// The distance above the baseline; negative below it.
    public let y: DrawingPoints
    /// A point from its coordinates.
    package init(x: DrawingPoints, y: DrawingPoints) { self.x = x; self.y = y }
}

/// A rectangle in the coordinates of ``MathPoint``.
public struct MathRect: Codable, Hashable, Sendable {
    /// The bottom-left corner.
    public let origin: MathPoint
    /// The width; not negative.
    public let width: DrawingPoints
    /// The height; not negative.
    public let height: DrawingPoints
    /// A rectangle; throws for a negative width or height.
    package init(origin: MathPoint, width: DrawingPoints, height: DrawingPoints) throws {
        guard width.value >= 0, height.value >= 0 else { throw ContractError.invalid("Negative rectangle extent") }
        self.origin = origin; self.width = width; self.height = height
    }
    private enum CodingKeys: String, CodingKey { case origin, width, height }
    /// Decodes a rectangle.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError.dataCorrupted` for a negative width or height.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let origin = try c.decode(MathPoint.self, forKey: .origin)
        let width = try c.decode(DrawingPoints.self, forKey: .width), height = try c.decode(DrawingPoints.self, forKey: .height)
        self = try decoding(decoder) { try Self(origin: origin, width: width, height: height) }
    }
}

/// The size of a laid-out formula, for placing it in a line of text.
public struct FormulaMetrics: Codable, Hashable, Sendable {
    /// The width the formula takes in the line.
    public let advance: DrawingPoints
    /// The height above the baseline.
    public let ascent: DrawingPoints
    /// The depth below the baseline, as a positive length.
    public let descent: DrawingPoints
    /// The height of the math axis above the baseline: the line that fraction
    /// bars and the minus sign are centered on.
    public let mathAxis: DrawingPoints
    /// The box that the drawn ink covers. It can reach beyond the advance,
    /// ascent and descent, for example for a slanted letter or a large operator.
    public let inkBounds: MathRect
    /// Metrics from their parts; throws for a
    /// negative advance, ascent or descent.
    package init(advance: DrawingPoints, ascent: DrawingPoints, descent: DrawingPoints,
                mathAxis: DrawingPoints, inkBounds: MathRect) throws {
        guard advance.value >= 0, ascent.value >= 0, descent.value >= 0 else {
            throw ContractError.invalid("Negative formula advance/ascent/descent")
        }
        self.advance = advance; self.ascent = ascent; self.descent = descent
        self.mathAxis = mathAxis; self.inkBounds = inkBounds
    }
    private enum CodingKeys: String, CodingKey { case advance, ascent, descent, mathAxis, inkBounds }
    /// Decodes metrics and checks them as the memberwise initializer does.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError.dataCorrupted` for a negative advance, ascent or descent.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let advance = try c.decode(DrawingPoints.self, forKey: .advance)
        let ascent = try c.decode(DrawingPoints.self, forKey: .ascent)
        let descent = try c.decode(DrawingPoints.self, forKey: .descent)
        let mathAxis = try c.decode(DrawingPoints.self, forKey: .mathAxis)
        let inkBounds = try c.decode(MathRect.self, forKey: .inkBounds)
        self = try decoding(decoder) {
            try Self(advance: advance, ascent: ascent, descent: descent, mathAxis: mathAxis, inkBounds: inkBounds)
        }
    }
}

/// Runs a checking initializer while decoding and reports a broken rule as
/// `DecodingError.dataCorrupted`.
private func decoding<Value>(_ decoder: any Decoder, _ body: () throws -> Value) throws -> Value {
    do { return try body() } catch let error as ContractError {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: error.message))
    }
}

package struct AffineTransform: Codable, Hashable, Sendable {
    package let a: Double
    package let b: Double
    package let c: Double
    package let d: Double
    package let translation: MathPoint
    package init(a: Double, b: Double, c: Double, d: Double, translation: MathPoint) throws {
        guard [a, b, c, d].allSatisfy(\.isFinite) else { throw ContractError.invalid("Nonfinite transform") }
        self.a = a; self.b = b; self.c = c; self.d = d; self.translation = translation
    }
    private enum CodingKeys: String, CodingKey { case a, b, c, d, translation }
    package init(from decoder: any Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(a: v.decode(Double.self, forKey: .a), b: v.decode(Double.self, forKey: .b),
                      c: v.decode(Double.self, forKey: .c), d: v.decode(Double.self, forKey: .d),
                      translation: v.decode(MathPoint.self, forKey: .translation))
    }
}
