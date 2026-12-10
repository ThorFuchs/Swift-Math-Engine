import Foundation
import SwiftMathModel

/// An observation of the bounded plain-text policy in the existing verified
/// STIX face. This value cannot be decoded or manufactured by a caller; it is
/// bound to the native owner's thread/lifetime and its exact font closure.
package struct PreparedOpenTypeText: Sendable {
    package let revision: String
    private let unicodeSelection: Bool
    package let closure: FontClosure
    package let ownerIdentity: UUID
    package let missingScalars: Set<UInt32>
    private let glyphs: [UInt32: OpenTypeGlyphMeasurement]

    package init(metrics: PreparedOpenTypeMetrics, glyphs: [UInt32: OpenTypeGlyphMeasurement],
                 missing: Set<UInt32>, unicodeSelection: Bool = false) throws {
        let selected = unicodeSelection ? TextOpenTypeUnicodeResourcePolicy.textScalars : TextOpenTypeResourcePolicy.textScalars
        guard metrics.profile == .openTypeW24,
              metrics.identity == (try OpenTypeMathResourceIdentity.w24(metrics.identity.face)),
              Set(glyphs.keys).isDisjoint(with: missing),
              Set(glyphs.keys).union(missing) == selected else {
            throw ContractError.invalid("OpenType text resource identity/coverage mismatch")
        }
        for (scalar, measurement) in glyphs {
            guard measurement.glyph == (try metrics.data.glyph(for: scalar)),
                  measurement.advance == (try metrics.data.advance(of: measurement.glyph)) else {
                throw ContractError.invalid("OpenType text native glyph differs from pinned raw font")
            }
        }
        if let space = glyphs[0xa0] {
            guard space.advance.value > 0, space.inkWidth.value == 0, space.inkHeight.value == 0 else {
                throw ContractError.invalid("OpenType text blank must have positive advance and no ink")
            }
        }
        closure = metrics.closure; ownerIdentity = metrics.ownerIdentity
        self.unicodeSelection = unicodeSelection
        revision = unicodeSelection ? TextOpenTypeUnicodeResourcePolicy.revision : TextOpenTypeResourcePolicy.revision
        self.glyphs = glyphs; missingScalars = missing
    }

    package func glyph(for scalar: UInt32) throws -> OpenTypeGlyphMeasurement {
        let selected = unicodeSelection ? TextOpenTypeUnicodeResourcePolicy.textScalars : TextOpenTypeResourcePolicy.textScalars
        guard selected.contains(scalar) else {
            throw OpenTypeDecodeFailure.unsupported("Scalar outside finite OpenType text policy")
        }
        guard let result = glyphs[scalar] else {
            throw OpenTypeDecodeFailure.missing("Text scalar absent from the pinned STIX face")
        }
        return result
    }
}
