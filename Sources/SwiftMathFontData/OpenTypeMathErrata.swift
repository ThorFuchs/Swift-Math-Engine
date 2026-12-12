import SwiftMathModel

/// Corrections to a pinned face's MATH data that the font itself gets wrong.
///
/// The raw decoder keeps the font's bytes as they are; `OpenTypeFontData` applies
/// these corrections only to its typed view (`construction(of:direction:)`).
/// A table belongs to one exact font file and MATH table. Every entry states the
/// complete original record it corrects, and the font is refused if a record
/// differs, so a correction never meets data it was not written for. The kinds
/// of correction are a closed set: today only an assembly's extender flags.
package struct OpenTypeMathErrata: Sendable {
    /// One assembly part as the font ships it.
    package struct Part: Hashable, Sendable {
        package let glyph, startConnector, endConnector, fullAdvance, flags: Int
    }

    /// An assembly whose extender flags mark the wrong parts.
    package struct ExtenderFlags: Sendable {
        package let direction: OpenTypeConstructionDirection
        package let baseGlyph: Int
        /// Bottom to top, or left to right, exactly as shipped.
        package let original: [Part]
        /// The corrected extender flag of each part, in the same order.
        package let extenders: [Bool]
        package let reason: String
    }

    package let revision: String
    package let fontSHA256, mathSHA256: String
    package let extenderFlags: [ExtenderFlags]

    /// The errata of a face; a face without errata has none.
    package static func of(_ face: OpenTypeMathFace) -> OpenTypeMathErrata? {
        switch face {
        case .stixTwo: nil
        case .ibmPlex: ibmPlex
        }
    }

    /// IBM Plex Math 1.000 (IBM/plex ba3013d): six vertical two-part assemblies
    /// flag the cap as extender instead of the extender piece. The mirrored
    /// assemblies (⌊ ↓ ⇓) are flagged correctly, and the connectors fit the
    /// corrected reading: the `.ext` piece connects over its full advance.
    /// Reported upstream as https://github.com/IBM/plex/issues/748; a fixed
    /// font has another hash, so these entries then no longer apply.
    static let ibmPlex = OpenTypeMathErrata(
        revision: "E.IBMPlexMath.errata.v1",
        fontSHA256: "55b36d7d83fe8d319c02bb0dc63749e12a96c910c3aab4e7aaa18b7c176e4d2a",
        mathSHA256: "0222fd7d9f4ebe6494c8d04229cc1a273d26bb7b525414f201ddca727f587733",
        extenderFlags: [
            swappedCap(base: 3541, ext: 3615, top: 4351, extAdvance: 1000, capConnector: 1186, capAdvance: 1250, "U+2308 ⌈"),
            swappedCap(base: 3542, ext: 3616, top: 4352, extAdvance: 1000, capConnector: 1186, capAdvance: 1250, "U+2309 ⌉"),
            swappedCap(base: 6000, ext: 6249, top: 6307, extAdvance: 698, capConnector: 438, capAdvance: 698, "U+2191 ↑"),
            swappedCap(base: 6041, ext: 6256, top: 6309, extAdvance: 698, capConnector: 356, capAdvance: 698, "U+21D1 ⇑"),
            swappedCap(base: 6075, ext: 6263, top: 6311, extAdvance: 698, capConnector: 301, capAdvance: 698, "U+27F0 ⟰"),
            swappedCap(base: 6101, ext: 6265, top: 6312, extAdvance: 698, capConnector: 322, capAdvance: 698, "U+290A ⤊"),
        ])

    /// A vertical `ext, top` assembly shipped with flags 0, 1 instead of 1, 0.
    private static func swappedCap(base: Int, ext: Int, top: Int, extAdvance: Int, capConnector: Int,
                                   capAdvance: Int, _ name: String) -> ExtenderFlags {
        .init(direction: .vertical, baseGlyph: base,
              original: [.init(glyph: ext, startConnector: 0, endConnector: extAdvance, fullAdvance: extAdvance, flags: 0),
                         .init(glyph: top, startConnector: capConnector, endConnector: 0, fullAdvance: capAdvance, flags: 1)],
              extenders: [true, false],
              reason: name + ": the cap is flagged as extender, the extender piece is not")
    }

    /// Assemblies whose flags contradict their connectors: an extender that does
    /// not connect over its full advance while a non-extender does on every
    /// inner side. Run on raw data, this finds exactly the entries a face's
    /// errata must hold.
    package static func suspectedSwappedExtenders(_ raw: OpenTypeRawMathTable) -> [(OpenTypeConstructionDirection, Int)] {
        guard let table = raw.variants else { return [] }
        var found: [(OpenTypeConstructionDirection, Int)] = []
        for (direction, records) in [(OpenTypeConstructionDirection.vertical, table.vertical), (.horizontal, table.horizontal)] {
            for record in records {
                guard let parts = record.assembly?.parts else { continue }
                func inner(_ i: Int) -> [Int] {
                    (i > 0 ? [parts[i].startConnector] : []) + (i < parts.count - 1 ? [parts[i].endConnector] : [])
                }
                let extenderFallsShort = parts.indices.contains { i in
                    parts[i].flags & 1 == 1 && inner(i).contains { $0 < parts[i].fullAdvance }
                }
                let capConnectsFully = parts.indices.contains { i in
                    parts[i].flags & 1 == 0 && inner(i).allSatisfy { $0 == parts[i].fullAdvance }
                }
                if extenderFallsShort && capConnectsFully { found.append((direction, record.glyph)) }
            }
        }
        return found
    }
}
