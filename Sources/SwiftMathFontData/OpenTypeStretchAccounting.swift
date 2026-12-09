import SwiftMathModel

/// Explicit diagnostic producer, separate from layout/resource/selection identity.
/// Encodable scalar state survives a refused attempt; it never substitutes an
/// outcome or reconstructs counts from the error message. No Apple objects.
package struct OpenTypeStretchAccounting: Encodable, Sendable {
    package static let revision = "W26.C.stretch-accounting.v1"
    package let producer: String
    package let constructionKey: OpenTypeConstructionKey
    package let target: FontDesignUnits
    package let requestedDirection: OpenTypeConstructionDirection
    package let partLimit, repeatLimit, workLimit: Int
    package internal(set) var phase = "entry"
    package internal(set) var sourcePartCount: Int?
    package internal(set) var sourceExtenderCount: Int?
    package internal(set) var repeatCount: Int?
    /// Full candidate instance count before any physical output allocation.
    package internal(set) var candidatePartCount: Int?
    package internal(set) var scannedPartIndex: Int?
    package internal(set) var countedPartsBeforePart: Int?
    package internal(set) var copiesAtPart: Int?
    /// Instances actually appended to the output array, not candidate counts.
    package internal(set) var generatedPartInstances = 0
    package internal(set) var workEntries = 0
    package internal(set) var remainingWork: Int
    package internal(set) var remainingParts: Int
    package internal(set) var attemptedWorkIncrement: Int?
    package internal(set) var chosenKind: OpenTypeStretchPlan.Kind?
    package internal(set) var chosenVariantIndex: Int?
    package internal(set) var succeeded = false
    package internal(set) var failureDescription: String?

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
