import Foundation

public protocol MathUnit: Sendable {}
public enum DrawingPointUnit: MathUnit {}
package enum EmUnit: MathUnit {}
package enum FontDesignUnit: MathUnit {}

/// Finite scalar; unit identity is a compile-time distinction, not a conversion rule.
public struct Measure<Unit: MathUnit>: Codable, Hashable, Sendable {
    public let value: Double
    public init(_ value: Double) throws {
        guard value.isFinite else { throw ContractError.invalid("Nonfinite dimension") }
        self.value = value
    }
    private init(zero: ()) { value = 0 }
    public static var zero: Self { Self(zero: ()) }
    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(Double.self))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
public typealias DrawingPoints = Measure<DrawingPointUnit>
package typealias EmLength = Measure<EmUnit>
package typealias FontDesignUnits = Measure<FontDesignUnit>

public struct MathPoint: Codable, Hashable, Sendable {
    public let x: DrawingPoints
    public let y: DrawingPoints
    public init(x: DrawingPoints, y: DrawingPoints) { self.x = x; self.y = y }
}

public struct MathRect: Codable, Hashable, Sendable {
    public let origin: MathPoint
    public let width: DrawingPoints
    public let height: DrawingPoints
    public init(origin: MathPoint, width: DrawingPoints, height: DrawingPoints) throws {
        guard width.value >= 0, height.value >= 0 else { throw ContractError.invalid("Negative rectangle extent") }
        self.origin = origin; self.width = width; self.height = height
    }
    private enum CodingKeys: String, CodingKey { case origin, width, height }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(origin: c.decode(MathPoint.self, forKey: .origin),
                      width: c.decode(DrawingPoints.self, forKey: .width),
                      height: c.decode(DrawingPoints.self, forKey: .height))
    }
}

public struct FormulaMetrics: Codable, Hashable, Sendable {
    public let advance: DrawingPoints
    public let ascent: DrawingPoints
    public let descent: DrawingPoints
    public let mathAxis: DrawingPoints
    public let inkBounds: MathRect
    public init(advance: DrawingPoints, ascent: DrawingPoints, descent: DrawingPoints,
                mathAxis: DrawingPoints, inkBounds: MathRect) throws {
        guard advance.value >= 0, ascent.value >= 0, descent.value >= 0 else {
            throw ContractError.invalid("Negative formula advance/ascent/descent")
        }
        self.advance = advance; self.ascent = ascent; self.descent = descent
        self.mathAxis = mathAxis; self.inkBounds = inkBounds
    }
    private enum CodingKeys: String, CodingKey { case advance, ascent, descent, mathAxis, inkBounds }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(advance: c.decode(DrawingPoints.self, forKey: .advance),
                      ascent: c.decode(DrawingPoints.self, forKey: .ascent),
                      descent: c.decode(DrawingPoints.self, forKey: .descent),
                      mathAxis: c.decode(DrawingPoints.self, forKey: .mathAxis),
                      inkBounds: c.decode(MathRect.self, forKey: .inkBounds))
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
