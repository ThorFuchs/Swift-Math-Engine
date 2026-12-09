import SwiftMathModel

/// Explicit diagnostic producer, separate from layout/resource/selection identity.
/// Encodable scalar state survives a refused attempt; it never substitutes an
/// outcome or reconstructs counts from the error message. No Apple objects.
public struct OpenTypeStretchAccounting: Encodable, Sendable {
    public static let revision = "W26.C.stretch-accounting.v1"
    public let producer: String
    public let constructionKey: OpenTypeConstructionKey
    public let target: FontDesignUnits
    public let requestedDirection: OpenTypeConstructionDirection
    public let partLimit, repeatLimit, workLimit: Int
    public internal(set) var phase = "entry"
    public internal(set) var sourcePartCount: Int?
    public internal(set) var sourceExtenderCount: Int?
    public internal(set) var repeatCount: Int?
    /// Full candidate instance count before any physical output allocation.
    public internal(set) var candidatePartCount: Int?
    public internal(set) var scannedPartIndex: Int?
    public internal(set) var countedPartsBeforePart: Int?
    public internal(set) var copiesAtPart: Int?
    /// Instances actually appended to the output array, not candidate counts.
    public internal(set) var generatedPartInstances = 0
    public internal(set) var workEntries = 0
    public internal(set) var remainingWork: Int
    public internal(set) var remainingParts: Int
    public internal(set) var attemptedWorkIncrement: Int?
    public internal(set) var chosenKind: OpenTypeStretchPlan.Kind?
    public internal(set) var chosenVariantIndex: Int?
    public internal(set) var succeeded = false
    public internal(set) var failureDescription: String?

    init(construction: OpenTypeGlyphConstruction, target: FontDesignUnits,
         direction: OpenTypeConstructionDirection, limits: OpenTypeStretchLimits) {
        producer = Self.revision
        constructionKey = construction.key; self.target = target; requestedDirection = direction
        partLimit = limits.parts; repeatLimit = limits.repeats; workLimit = limits.work
        remainingWork = limits.work; remainingParts = limits.parts
    }
}

/// Request-local synchronous accumulator. The public result is a flat value;
/// this reference never crosses a worker or enters an engine/logical document.
final class OpenTypeStretchCounter {
    var value: OpenTypeStretchAccounting
    init(_ construction: OpenTypeGlyphConstruction, _ target: FontDesignUnits,
         _ direction: OpenTypeConstructionDirection, _ limits: OpenTypeStretchLimits) {
        value = .init(construction:construction,target:target,direction:direction,limits:limits)
    }
}
