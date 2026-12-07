import Foundation

/// The selected, verified face cannot represent the requested text.
package struct SharedTextShapingFailure: Error, Sendable {
    package let message: String
    package init(_ message: String) { self.message = message }
}

/// Backend-independent observations from one verified, request-local text face.
package struct SharedTextShapedGlyph: Sendable {
    package let id: GlyphID
    package let utf16Index: Int
    package let x, y, advance: Double
    package let inkX, inkY, inkWidth, inkHeight: Double
    package init(id: GlyphID, utf16Index: Int, x: Double, y: Double, advance: Double,
                 inkX: Double, inkY: Double, inkWidth: Double, inkHeight: Double) {
        self.id = id; self.utf16Index = utf16Index; self.x = x; self.y = y; self.advance = advance
        self.inkX = inkX; self.inkY = inkY; self.inkWidth = inkWidth; self.inkHeight = inkHeight
    }
}
package struct SharedTextShapedRun: Sendable {
    package let face: FontResource
    package let glyphs: [SharedTextShapedGlyph]
    package let width, ascent, descent, xHeight: Double
    package init(face: FontResource, glyphs: [SharedTextShapedGlyph], width: Double, ascent: Double, descent: Double, xHeight: Double) {
        self.face = face; self.glyphs = glyphs; self.width = width; self.ascent = ascent; self.descent = descent; self.xHeight = xHeight
    }
}

/// Maps backend clusters onto the authenticated notation leaves and their source spans.
package enum SharedTextRunPreparer {
    package static func prepare(_ projection: SharedOpenTypeTextProjection, mathRequest: LayoutRequest,
                                request: LayoutRequest, token: RequestToken, owner: UUID,
                                styledDigit: ((NotationNode, FontAtomRecipe) throws -> PreparedOpenTypeMixedText.Run)? = nil,
                                mathSymbol: ((NotationNode) throws -> PreparedOpenTypeMixedText.Run)? = nil,
                                shape: (OpenTypeTextFace, String) throws -> SharedTextShapedRun) throws -> PreparedOpenTypeSharedText {
        guard projection.compilation.notation == request.notation, mathRequest.notation == request.notation else {
            throw ContractError.invalid("Shared shaping requires the current authenticated source")
        }
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], covered = Set<NodeID>(), runs: [PreparedOpenTypeMixedText.Run] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text source node") }
            if let accent = node.textIntent?.groupedAccent {
                let command = accent.command, spans = accent.contributors, style = accent.style
                guard let face = OpenTypeTextFace.sharedFace(for: style),
                      let scalar = UnicodeScalar(command.presentationScalar) else { throw ContractError.invalid("Missing grouped accent face") }
                let xHeight = try shape(face, "x").xHeight
                guard xHeight.isFinite, xHeight > 0 else { throw ContractError.invalid("Missing selected text x-height") }
                if command == .circled {
                    guard let mathSymbol else { throw ContractError.invalid("Missing grouped circle owner") }
                    let mark = try mathSymbol(node)
                    guard mark.owner == id, mark.covered == [id], mark.face == mathRequest.resources.fonts.first?.id,
                          mark.glyphs.count == 1, mark.glyphs[0].nodes == [id], mark.glyphs[0].spans == spans else {
                        throw ContractError.invalid("Grouped circle lost its source or font identity")
                    }
                    runs.append(.init(owner: id, covered: [], face: mark.face, glyphs: mark.glyphs,
                                      advance: mark.advance, accentXHeight: xHeight))
                } else {
                    let mark = try shape(face, String(scalar))
                    guard mark.face == (try face.resource()), mark.glyphs.count == 1 else { throw ContractError.invalid("Invalid grouped accent glyph") }
                    let item = mark.glyphs[0]
                    let glyph = PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x, y: item.y,
                        inkX: item.inkX, inkY: item.inkY, inkWidth: item.inkWidth, inkHeight: item.inkHeight,
                        nodes: [id], spans: spans)
                    runs.append(.init(owner: id, covered: [], face: mark.face.id, glyphs: [glyph],
                                      advance: mark.width, accentXHeight: xHeight))
                }
            }
            if case .row(let children) = node.kind {
                var offset = 0
                while offset < children.count {
                    let first = children[offset]
                    guard let leaf = nodes[first], let content = leaf.textIntent?.leafContent,
                          content.kind == .ordinary || content.kind == .space, atoms[first]?.textStyle != nil else { offset += 1; continue }
                    if projection.compilation.request.selection == .sharedV15,
                       let scalar = content.logicalText.unicodeScalars.first?.value,
                       content.logicalText.unicodeScalars.count == 1, SharedTextUnicodeV15.openTypeMathSymbols.contains(scalar) {
                        guard let mathSymbol, covered.insert(first).inserted else { throw ContractError.invalid("Missing exact mathematical text symbol owner") }
                        let run = try mathSymbol(leaf)
                        guard run.owner == first, run.covered == [first], run.face == mathRequest.resources.fonts.first?.id,
                              run.glyphs.count == 1, run.glyphs[0].nodes == [first], run.glyphs[0].spans == content.spans else {
                            throw ContractError.invalid("Mathematical text symbol lost its source or font identity")
                        }
                        runs.append(run); offset += 1; continue
                    }
                    let fullAccent = SharedTextUnicodeV15.accentCommand(for: content.logicalText) == .circled
                    var group: [(NodeID, [SourceSpan], String)] = [(first, content.spans, content.logicalText)]; offset += 1
                    while !fullAccent, offset < children.count, let next = nodes[children[offset]], let nextContent = next.textIntent?.leafContent,
                          (nextContent.kind == .ordinary || nextContent.kind == .space),
                          SharedTextUnicodeV15.accentCommand(for: nextContent.logicalText) != .circled,
                          !(projection.compilation.request.selection == .sharedV15 && nextContent.logicalText.unicodeScalars.count == 1 &&
                            nextContent.logicalText.unicodeScalars.first.map { SharedTextUnicodeV15.openTypeMathSymbols.contains($0.value) } == true),
                          atoms[next.id]?.textStyle == atoms[first]?.textStyle {
                        group.append((next.id, nextContent.spans, nextContent.logicalText)); offset += 1
                    }
                    guard group.count <= 1024, group.allSatisfy({ $0.2.utf16.count == 1 ||
                          (projection.compilation.request.selection == .sharedV15 && SharedTextUnicodeV15.accentCommand(for: $0.2) != nil) }),
                          group.allSatisfy({ covered.insert($0.0).inserted }), let style = atoms[first]?.textStyle,
                          let face = OpenTypeTextFace.sharedFace(for: style) else { throw ContractError.invalid("Invalid or unselected shared text run") }
                    let shaped = try shape(face, group.map(\.2).joined())
                    guard shaped.face == (try face.resource()), shaped.width.isFinite, shaped.width >= 0,
                          shaped.ascent.isFinite, shaped.descent.isFinite, shaped.ascent >= 0, shaped.descent >= 0 else {
                        throw ContractError.invalid("Shaper returned invalid face or metrics")
                    }
                    var offsets = [0]
                    for entry in group { offsets.append(offsets[offsets.count - 1] + entry.2.utf16.count) }
                    guard let total = offsets.last, total <= 1024 else { throw ContractError.limitExceeded("shared text UTF-16 budget") }
                    let starts = Array(Set(shaped.glyphs.map(\.utf16Index))).sorted()
                    guard starts.first == 0 else { throw ContractError.invalid("Missing shared initial text cluster") }
                    let left = fullAccent ? min(0, shaped.glyphs.map { $0.x + $0.inkX }.min() ?? 0) : 0
                    let right = fullAccent ? max(shaped.width, shaped.glyphs.map { $0.x + $0.inkX + $0.inkWidth }.max() ?? shaped.width) : shaped.width
                    let glyphs = try shaped.glyphs.map { item -> PreparedOpenTypeStyledText.Glyph in
                        guard let i = starts.firstIndex(of: item.utf16Index) else { throw ContractError.invalid("Missing shared text cluster") }
                        let end = i + 1 < starts.count ? starts[i + 1] : total
                        guard item.utf16Index >= 0, item.utf16Index < end, end <= total,
                              [item.x, item.y, item.advance, item.inkX, item.inkY, item.inkWidth, item.inkHeight].allSatisfy(\.isFinite) else {
                            throw ContractError.invalid("Invalid shared cluster bounds or geometry")
                        }
                        let indexes = group.indices.filter { offsets[$0] < end && offsets[$0 + 1] > item.utf16Index }
                        guard !indexes.isEmpty else { throw ContractError.invalid("Cluster has no source contributor") }
                        let cluster = indexes.map { group[$0] }
                        var retained = 0
                        for entry in cluster {
                            guard retained <= request.notation.budgets.drawOperations,
                                  entry.1.count <= request.notation.budgets.drawOperations - retained else { throw ContractError.limitExceeded("shared text cluster contributors") }
                            retained += entry.1.count
                        }
                        return .init(glyph: item.id, x: item.x - left, y: item.y, inkX: item.inkX, inkY: item.inkY,
                                     inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: cluster.map(\.0), spans: cluster.flatMap(\.1))
                    }
                    runs.append(.init(owner: first, covered: group.map(\.0), face: shaped.face.id, glyphs: glyphs, advance: right - left))
                }
            }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else { throw ContractError.limitExceeded("shared text traversal") }
            pending.append(contentsOf: node.kind.children.reversed())
        }
        let expected = Set(projection.atoms.filter { $0.textStyle != nil }.map(\.nodeID))
        guard covered == expected else { throw ContractError.invalid("Incomplete shared text coverage") }
        for node in request.notation.draft.nodes {
            guard let recipe = node.fontRecipe, StyledDigitContract.admits(recipe) else { continue }
            guard let styledDigit else { throw ContractError.invalid("Missing exact styled-digit owner") }
            let run = try styledDigit(node, recipe)
            let selectedFace = try StyledDigitContract.resources().first { $0.postScriptName == "KaTeX_" + recipe.physicalFace.rawValue }
            guard let selectedFace, run.owner == node.id, run.covered == [node.id], run.face == selectedFace.id,
                  run.glyphs.count == 1, run.glyphs[0].nodes == [node.id], run.glyphs[0].spans == node.origin.spans,
                  request.resources.fonts.contains(selectedFace), covered.insert(node.id).inserted else {
                throw ContractError.invalid("Styled digit lost its exact font or original source")
            }
            runs.append(run)
        }
        guard (!runs.isEmpty || (projection.compilation.request.selection == .sharedV15 && expected.isEmpty)),
              runs.reduce(0, { $0 + $1.glyphs.count }) <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete shared text source preparation")
        }
        return .init(compilation: projection.compilation, mathRequest: mathRequest, request: request, token: token, owner: owner, runs: runs)
    }
}
