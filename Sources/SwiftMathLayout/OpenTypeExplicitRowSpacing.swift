import SwiftMathModel

/// Geometry plan for a row containing class-bearing atoms and classless explicit
/// glue. It reuses the existing TeX class table, retaining signed explicit widths
/// independently. No source, glyph, font or registry substitution occurs here.
enum OpenTypeExplicitRowSpacing {
    struct Entry {
        /// Nil means explicit glue, not a zero-width ordinary atom.
        let atomClass: AtomClass?
        let style: MathStyle
        let localSize: DrawingPoints
    }
    struct Plan {
        let effectiveClasses: [AtomClass?]
        /// Space inserted before each original entry. Explicit advances remain
        /// on their own boxes and are never replaced by this automatic space.
        let leading: [Double]
    }

    static func plan(_ entries: [Entry]) throws -> Plan {
        guard entries.count <= 16_384 else {
            throw ContractError.limitExceeded("Explicit OpenType row node budget")
        }
        let originalClasses = entries.compactMap(\.atomClass)
        let cancelled = OpenTypeCommonSpacing.cancelled(originalClasses)
        var effective: [AtomClass?] = []
        var leading: [Double] = []
        effective.reserveCapacity(entries.count); leading.reserveCapacity(entries.count)
        var nextClass = 0
        var previous: AtomClass?
        for entry in entries {
            guard entry.localSize.value > 0, entry.localSize.value <= 4096 else {
                throw ContractError.invalid("Explicit OpenType row requires supported local size")
            }
            guard entry.atomClass != nil else {
                effective.append(nil); leading.append(0); continue
            }
            let current = cancelled[nextClass]; nextClass += 1
            let tight = entry.style == .script || entry.style == .scriptScript
            let mu = previous.map { OpenTypeCommonSpacing.mu($0, current, tight: tight) } ?? 0
            let advance = Double(mu) / 18 * entry.localSize.value
            guard advance.isFinite else { throw ContractError.limitExceeded("Nonfinite OpenType class spacing") }
            effective.append(current); leading.append(advance); previous = current
        }
        return .init(effectiveClasses: effective, leading: leading)
    }
}
