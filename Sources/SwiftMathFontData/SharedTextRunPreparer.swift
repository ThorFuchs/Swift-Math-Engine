import Foundation
import SwiftMathModel

/// Maps the one grammar's text leaves onto shaped runs, independent of the font
/// backend. The backend only shapes a checked string in one selected face:
/// Core Text on Apple platforms, HarfBuzz elsewhere.
package enum SharedTextRunPreparer {
    package typealias Shape = (OpenTypeTextFace, String) throws -> SharedTextShapedRun

    /// The finite text repertoire a run may hold: printable ASCII, NBSP, the
    /// pound sign, é, ü, α and the shared precomposed accents.
    package static func admits(_ text: String) -> Bool {
        let units = Array(text.utf16)
        return !units.isEmpty && units.count <= 1024 && units.allSatisfy {
            (0x20...0x7e).contains($0) || $0 == 0x00a0 || $0 == 0x00a3 || [0x00e9, 0x00fc, 0x03b1].contains($0)
                || SharedTextUnicodeV12.scalars.contains(UInt32($0)) || KaTeXTextSymbols.scalars.contains(UInt32($0))
        }
    }

    /// One ASCII or dotless letter with a combining mark; authored i and j
    /// become the dotless letters before an above or below mark.
    package static func accentString(base: UInt32, command: TextAccentCommand) throws -> String {
        guard ((65...90).contains(base) || (97...122).contains(base) || base == 0x0131 || base == 0x0237),
              let scalar = command.combiningScalar, let mark = UnicodeScalar(scalar),
              let letter = UnicodeScalar(base == 105 ? 0x0131 : base == 106 ? 0x0237 : base) else {
            throw ContractError.invalid("Unselected expanded accent")
        }
        return String(letter) + String(mark)
    }

    package static func prepare(_ projection: SharedOpenTypeTextProjection, request: LayoutRequest, mathRequest: LayoutRequest,
                                token: RequestToken, math: PreparedOpenTypeMetrics, mathFace: OpenTypeMathFace,
                                size: DrawingPoints, fallback: SystemTextFallback? = nil,
                                shape: Shape) throws -> PreparedOpenTypeSharedText {
        guard projection.profile == math.profile, projection.notation == request.notation else {
            throw ContractError.invalid("Shared shaping requires its current authenticated source and owner")
        }
        func shapeText(_ face: OpenTypeTextFace, _ text: String) throws -> SharedTextShapedRun {
            guard admits(text) else { throw ContractError.invalid("Styled shaping is restricted to finite ASCII runs") }
            return try shape(face, text)
        }
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], covered = Set<NodeID>(), runs: [PreparedOpenTypeMixedText.Run] = []
        var systemFonts: [FontResource] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text source node") }
            // A text accent shapes its one base letter with the combining mark,
            // so the face positions the mark.
            if case .accent(let command, _, _) = node.textIntent, case .group(let child) = node.kind,
               let leaf = nodes[child], let content = leaf.textIntent?.leafContent, content.kind == .ordinary,
               content.logicalText.unicodeScalars.count == 1, let base = content.logicalText.unicodeScalars.first?.value {
                guard let style = atoms[child]?.textStyle, style.inheritedMathFont == nil else {
                    throw ContractError.invalid("Unselected shared text family")
                }
                let face = try OpenTypeTextFace.selecting(style, math: mathFace)
                guard covered.insert(child).inserted, content.spans.count <= request.notation.budgets.drawOperations else {
                    throw ContractError.invalid("Invalid shared text accent")
                }
                if command == .circled {
                    // \textcircled centres the base letter in the math face's large circle.
                    let baseRun = try shapeText(face, content.logicalText)
                    let circle = try math.glyph(for: 0x25ef)
                    func points(_ value: FontDesignUnits) throws -> Double { try math.data.points(value, at: size).value }
                    let width = max(baseRun.width, try points(circle.advance))
                    let circleX = (width - (try points(circle.advance))) / 2
                    let baseX = (width - baseRun.width) / 2
                    let ink = baseRun.glyphs.filter { $0.inkWidth > 0 && $0.inkHeight > 0 }
                    guard !ink.isEmpty else { throw ContractError.invalid("Circled base has no observed ink") }
                    let bottom = ink.map { $0.y + $0.inkY }.reduce(.infinity, min), top = ink.map { $0.y + $0.inkY + $0.inkHeight }.reduce(-.infinity, max)
                    let circleY = (bottom + top) / 2 - ((try points(circle.inkY)) + (try points(circle.inkHeight)) / 2)
                    var glyphs = baseRun.glyphs.map { item in
                        PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x + baseX, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [child], spans: content.spans)
                    }
                    glyphs.append(.init(glyph: circle.glyph, x: circleX, y: circleY,
                        inkX: try points(circle.inkX), inkY: try points(circle.inkY), inkWidth: try points(circle.inkWidth),
                        inkHeight: try points(circle.inkHeight), nodes: [child], spans: content.spans, font: math.identity.font.id))
                    runs.append(.init(owner: child, covered: [child], face: baseRun.face.id, glyphs: glyphs, advance: width))
                    continue
                }
                let shaped = try shape(face, accentString(base: base, command: command))
                let glyphs = shaped.glyphs.map { item in
                    PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                        inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [child], spans: content.spans)
                }
                runs.append(.init(owner: child, covered: [child], face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
            }
            if case .row(let children) = node.kind {
                var offset = 0
                while offset < children.count {
                    let first = children[offset]
                    guard let leaf = nodes[first], let content = leaf.textIntent?.leafContent,
                          content.kind == .ordinary || content.kind == .space, atoms[first]?.textStyle != nil else { offset += 1; continue }
                    var group: [(NodeID, [SourceSpan], String)] = [(first, content.spans, content.logicalText)]; offset += 1
                    // Characters the text faces have are shaped together; each
                    // other one is drawn on its own with an installed font.
                    let admitted = admits(content.logicalText)
                    // A run holds at most 1,024 characters; longer text, such as a
                    // long \text{…} or a formula drawn as its source after an
                    // error, continues in the next run.
                    while offset < children.count, group.count < 1024, let next = nodes[children[offset]],
                          let nextContent = next.textIntent?.leafContent,
                          nextContent.kind == .ordinary || nextContent.kind == .space, atoms[next.id]?.textStyle == atoms[first]?.textStyle,
                          admitted, admits(nextContent.logicalText) {
                        group.append((next.id, nextContent.spans, nextContent.logicalText)); offset += 1
                    }
                    guard let style = atoms[first]?.textStyle, style.inheritedMathFont == nil else {
                        throw ContractError.invalid("Unselected shared text family")
                    }
                    if !admitted {
                        guard let scalar = content.logicalText.unicodeScalars.first?.value,
                              content.logicalText.unicodeScalars.count == 1, covered.insert(first).inserted else {
                            throw ContractError.invalid("Invalid shared text run")
                        }
                        let wanted = SystemTextFallback.Style(family: style.family ?? .roman, bold: style.weight == .bold,
                                                              italic: style.shape == .italic)
                        guard let found = try fallback?.glyph(scalar, style: wanted) else {
                            throw ContractError.invalid("The math font has no text glyph for " + KaTeXFace.quoted(scalar))
                        }
                        let em = size.value
                        if !systemFonts.contains(where: { $0.id == found.font.id }) { systemFonts.append(found.font) }
                        let glyph = PreparedOpenTypeStyledText.Glyph(glyph: found.glyph, x: 0, y: 0, inkX: found.inkX * em,
                            inkY: found.inkY * em, inkWidth: found.inkWidth * em, inkHeight: found.inkHeight * em,
                            nodes: [first], spans: content.spans, font: found.font.id)
                        runs.append(.init(owner: first, covered: [first], face: found.font.id, glyphs: [glyph],
                                          advance: found.advanceEm * em))
                        continue
                    }
                    guard group.count <= 1024, group.allSatisfy({ $0.2.utf16.count == 1 }),
                          group.allSatisfy({ covered.insert($0.0).inserted }) else { throw ContractError.invalid("Invalid shared text run") }
                    let face = try OpenTypeTextFace.selecting(style, math: mathFace)
                    let shaped = try shapeText(face, group.map(\.2).joined())
                    let starts = Array(Set(shaped.glyphs.map(\.utf16Index))).sorted()
                    guard starts.first == 0 else { throw ContractError.invalid("Missing shared initial text cluster") }
                    let glyphs = try shaped.glyphs.map { item -> PreparedOpenTypeStyledText.Glyph in
                        guard let i = starts.firstIndex(of: item.utf16Index) else { throw ContractError.invalid("Missing shared text cluster") }
                        let end = i + 1 < starts.count ? starts[i + 1] : group.count
                        guard item.utf16Index < end, end <= group.count else { throw ContractError.invalid("Invalid shared cluster bounds") }
                        let cluster = group[item.utf16Index..<end]
                        var retained = 0
                        for entry in cluster {
                            guard retained <= request.notation.budgets.drawOperations,
                                  entry.1.count <= request.notation.budgets.drawOperations - retained else {
                                throw ContractError.limitExceeded("shared text cluster contributors")
                            }
                            retained += entry.1.count
                        }
                        return .init(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: cluster.map(\.0), spans: cluster.flatMap(\.1))
                    }
                    runs.append(.init(owner: first, covered: group.map(\.0), face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
                }
            }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else { throw ContractError.limitExceeded("shared text traversal") }
            pending.append(contentsOf: node.kind.children.reversed())
        }
        let expected = Set(projection.atoms.filter { $0.textStyle != nil }.map(\.nodeID))
        // Text that holds only math, as in \text{$x$}, has no text run.
        guard covered == expected, !runs.isEmpty || expected.isEmpty,
              runs.reduce(0, { $0 + $1.glyphs.count }) <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete shared text source preparation")
        }
        return .init(notation: projection.notation, profile: projection.profile, mathRequest: mathRequest, request: request,
                     token: token, owner: math.ownerIdentity, runs: runs, systemFonts: systemFonts)
    }
}
