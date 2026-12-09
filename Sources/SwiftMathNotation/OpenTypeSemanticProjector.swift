import SwiftMathModel

/// A source/semantic boundary failure, before any font lookup or partial layout.
package struct OpenTypeProjectionFailure: Error, Equatable, Sendable {
    package let code: Diagnostic.Code
    package let nodeID: NodeID?
    package let message: String

    package init(code: Diagnostic.Code, nodeID: NodeID? = nil, message: String) {
        self.code = code; self.nodeID = nodeID; self.message = message
    }
}

/// Finite O1 projection of existing logical notation. This never reads TeX,
/// compatibility glyph encodings, fonts, cmap tables or geometry.
package struct OpenTypeSemanticProjector: Sendable {
    package static let producer = "W17.B.OpenType.semantic.v1"
    package static let fractionProducer = "W18.B.OpenType.fractions.v1"
    package static let delimiterProducer = "W19.B.OpenType.delimiters.v1"
    package init() {}

    package func projectMacro(_ compilation: AuthenticatedMacroCompilation) throws -> OpenTypeSemanticProjection {
        return try projectEveryday(compilation.notation, profile: compilation.request.selection.openTypeProfile)
    }

    package func project(_ document: ValidatedNotationDocument) throws -> OpenTypeSemanticProjection {
        try project(document, profile: .openTypeO1)
    }

    /// Explicit finite profile selection. Historical O1 semantics remain closed;
    /// only O2 admits original ordinary/default-rule frac/dfrac/tfrac structure.
    package func project(_ document: ValidatedNotationDocument, profile: LayoutProfile) throws -> OpenTypeSemanticProjection {
        if profile == .openTypeW25V5 { return try projectEveryday(document, profile: .openTypeW25V5) }
        if profile == .openTypeRC1BraceLabelsV1 { return try projectEveryday(document, profile: .openTypeRC1BraceLabelsV1) }
        if (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))) { return try projectEveryday(document, profile: profile) }
        if profile == .openTypeW25V4 { return try projectEveryday(document, profile: .openTypeW25V4) }
        // Physical accent roles do not change this retained logical document.
        if profile == .openTypeW25V3 { return try projectEveryday(document, profile: .openTypeW25V3) }
        if profile == .openTypeW25V2 { return try projectEveryday(document, profile: .openTypeW25V2) }
        if profile == .openTypeW25 { return try projectEveryday(document, profile: .openTypeW25) }
        if profile == .openTypeW24 { return try projectEveryday(document) }
        if profile == .openTypeW23 { return try projectCommon(document) }
        if profile == .openTypeO3 { return try projectDelimiters(document) }
        guard [.openTypeO1, .openTypeO1V2, .openTypeO2].contains(profile) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Unadmitted OpenType semantic profile")
        }
        let selectedProducer = profile == .openTypeO2 ? Self.fractionProducer : Self.producer
        guard selectedProducer == (try OpenTypeMathContract.projectionProducer(for: profile)) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "OpenType projection implementation/producer mismatch")
        }
        let map = try OpenTypeMathContract.semanticMapIdentity
        // Bind this finite implementation to the exact reviewed map bytes. A
        // later shared identity must not silently relabel this implementation.
        guard map.revision == "W17.O1.semantic69.v1",
              map.digest.hex == "4d0d9e0c35b6fe832a61bfc0bfe7f553b288c587a11fb0934c322ac435aaf6a2",
              document.schemaVersion == FeatureContract.schemaVersion,
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry.revision == "E16.features-primary-dotless.v1",
              document.draft.registry.digest.hex == "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2" else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O1 requires the exact semantic69 and primary-dotless notation context")
        }
        guard document.draft.producer == .compatibilityCompiler(revision: "W16.B.TeX.features-dotless.v1") else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O1 notation compiler producer mismatch")
        }
        guard document.draft.sources.definitions.isEmpty else {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "O1 does not admit author definitions")
        }

        var atoms: [OpenTypeSemanticAtom] = []
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        // The retained validated tree remains the sole structure/style/origin
        // authority. Every real atom gets one record, including number runs.
        for node in document.draft.nodes {
            guard node.fontScope == nil, node.fontRecipe == nil, node.atomClassOverride == nil,
                  node.operatorIntent == nil, node.delimiterIntent == nil, node.fenceIntent == nil,
                  node.operatorNameAtom == nil, node.glueIntent == nil, node.spaceIntent == nil,
                  node.decorationIntent == nil,
                  node.generalizedFractionIntent == nil || (profile == .openTypeO2 && Self.admitsFraction(node)) else {
                throw unsupported(node, "Intent is outside the finite O1 atom/side-script surface")
            }
            if node.mathStyle != nil {
                switch node.kind {
                case .row, .group: break
                default: throw unsupported(node, "Math style requires an original row/group boundary")
                }
            }
            switch node.kind {
            case .row, .group: break
            case .scripts(_, _, _, .side): break
            case .fraction:
                guard profile == .openTypeO2 else {
                    throw unsupported(node, "Notation kind/attachment is outside finite O1")
                }
                guard Self.admitsFraction(node) else {
                    throw unsupported(node, "Fraction intent is outside finite O2 frac/dfrac/tfrac admission")
                }
            case .atom(let text, let role, let atomClass, let variant):
                let logical = node.coreText ?? text
                var scalars: [UInt32] = []
                if role == .number, atomClass == .ordinary, variant == .normal {
                    for scalar in logical.unicodeScalars {
                        guard (0x30...0x39).contains(scalar.value) else {
                            throw unsupported(node, "O1 number atoms contain only ordinary normal digits")
                        }
                        guard scalars.count < 16_384 else {
                            throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id, message: "O1 per-atom scalar payload budget exceeded")
                        }
                        try debit(&remaining, node: node)
                        scalars.append(scalar.value)
                    }
                } else {
                    var input = logical.unicodeScalars.makeIterator()
                    guard let scalar = input.next(), input.next() == nil,
                          let projected = Self.scalar(scalar.value, role: role, atomClass: atomClass, variant: variant) else {
                        throw unsupported(node, "Logical atom tuple is outside the exact semantic69 map")
                    }
                    try debit(&remaining, node: node)
                    scalars.append(projected)
                }
                guard !scalars.isEmpty else { throw unsupported(node, "Empty logical atom") }
                atoms.append(try .init(nodeID: node.id, scalars: scalars, atomClass: atomClass, variant: variant))
            default: throw unsupported(node, "Notation kind/attachment is outside finite O1")
            }
        }
        return try .init(document: document, semanticMap: map, producer: selectedProducer, atoms: atoms, profile: profile)
    }

    /// Recompute semantic meaning at a trust boundary. Model validation proves
    /// shape/coverage; it cannot prove that an arbitrary valid scalar is the
    /// correct projection of its retained logical atom.
    @discardableResult
    package func validate(_ projection: OpenTypeSemanticProjection) throws -> OpenTypeSemanticProjection {
        if (projection.profile == .openTypeMacroStructuresV2 || (projection.profile == .openTypeMacroDefinitionsV1 || (projection.profile == .openTypeMacroDefinitionsV2 || projection.profile == .openTypeMacroBuiltinsV1))) || projection.profile == .openTypeMacroStructuresV1 || projection.profile == .openTypeMacroScriptsV1 || projection.profile == .openTypeMacroSymbolsV1 || projection.profile == .openTypeW24 || projection.profile == .openTypeW25 || projection.profile == .openTypeW25V2 || projection.profile == .openTypeW25V3 || projection.profile == .openTypeW25V4 || projection.profile == .openTypeW25V5 || (projection.profile == .openTypeRC1BraceLabelsV1 || (projection.profile == .openTypeMacroSharedV1 || projection.profile == .openTypeMacroSharedV2 || (projection.profile == .openTypeMacroSharedV3 || (projection.profile == .openTypeMacroSharedV4 || (projection.profile == .openTypeMacroSharedV5 || (projection.profile == .openTypeMacroSharedV6 || (projection.profile == .openTypeMacroSharedV7 || (projection.profile == .openTypeMacroSharedV8 || (projection.profile == .openTypeMacroSharedV9 || (projection.profile == .openTypeMacroSharedV10 || (projection.profile == .openTypeMacroSharedV11 || (projection.profile == .openTypeMacroSharedV12 || (projection.profile == .openTypeMacroSharedV13 || (projection.profile == .openTypeMacroSharedV14 || projection.profile == .openTypeMacroSharedV15)))))))))))))) {
            return try validateEveryday(projection)
        }
        if projection.profile == .openTypeW23 { return try validateCommon(projection) }
        if projection.profile == .openTypeO3 { return try validateDelimiters(projection) }
        guard projection.semanticMap == (try OpenTypeMathContract.semanticMapIdentity),
              projection.producer == (try OpenTypeMathContract.projectionProducer(for: projection.profile)) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O1 semantic map/producer mismatch")
        }
        let expected = try project(projection.document, profile: projection.profile)
        guard projection.atoms.count == expected.atoms.count else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O1 semantic atom coverage mismatch")
        }
        var actual: [NodeID: OpenTypeSemanticAtom] = [:]
        for atom in projection.atoms {
            guard actual.updateValue(atom, forKey: atom.nodeID) == nil else {
                throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: atom.nodeID, message: "Duplicate O1 semantic atom")
            }
        }
        for atom in expected.atoms {
            guard let value = actual[atom.nodeID], value.scalars == atom.scalars,
                  value.atomClass == atom.atomClass, value.variant == atom.variant else {
                throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: atom.nodeID, message: "O1 scalar/intent differs from original logical notation")
            }
        }
        return projection
    }

    private static func admitsFraction(_ node: NotationNode) -> Bool {
        guard case .fraction(_, _, let style, let bar) = node.kind, bar else { return false }
        guard let intent = node.generalizedFractionIntent else { return style == .inherited }
        guard intent.thickness == .defaultRule, intent.thicknessOrigin == nil,
              intent.leftDelimiterID == nil, intent.rightDelimiterID == nil else { return false }
        switch intent.command {
        case .dfrac: return intent.style == .display && style == .display
        case .tfrac: return intent.style == .text && style == .text
        default: return false
        }
    }

    private static func scalar(_ value: UInt32, role: AtomRole, atomClass: AtomClass, variant: MathVariant) -> UInt32? {
        if role == .identifier, atomClass == .ordinary, variant == .italic {
            switch value {
            case 0x41...0x5A: return 0x1D434 + value - 0x41
            case 0x61...0x7A: return value == 0x68 ? 0x210E : 0x1D44E + value - 0x61
            case 0x3B1: return 0x1D6FC
            case 0x3B2: return 0x1D6FD
            case 0x3B3: return 0x1D6FE
            case 0x3B8: return 0x1D703
            default: return nil
            }
        }
        guard role == .symbol, variant == .normal else { return nil }
        switch (value, atomClass) {
        case (0x2B, .binary): return 0x2B
        case (0x2212, .binary): return 0x2212
        case (0x3D, .relation): return 0x3D
        default: return nil
        }
    }

    private func debit(_ remaining: inout Int, node: NotationNode) throws {
        guard remaining > 0 else {
            throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id, message: "O1 semantic scalar payload budget exceeded")
        }
        remaining -= 1
    }

    private func unsupported(_ node: NotationNode, _ message: String) -> OpenTypeProjectionFailure {
        .init(code: .unsupportedFeature, nodeID: node.id, message: message)
    }
}

// O3 is a separate finite semantic branch. The historical69/profile paths above
// retain their original guards, scalar meaning, record ordering and wire policy.
extension OpenTypeSemanticProjector {
    private func projectDelimiters(_ document: ValidatedNotationDocument) throws -> OpenTypeSemanticProjection {
        let map = try OpenTypeMathContract.semanticMapIdentity(for: .openTypeO3)
        guard map.revision == "W19.O3.semantic83.v1",
              map.digest.hex == "a08193e55eb5b1f89477278f459b0374d5ab1825e9ef139c3135444aa399921a",
              Self.delimiterProducer == (try OpenTypeMathContract.projectionProducer(for: .openTypeO3)),
              document.draft.sources.primary.profile == .katex019,
              OpenTypeMathContract.delimiterSemanticScalars == [40, 41, 91, 93, 123, 125, 8739, 8741, 8968, 8969, 8970, 8971, 10216, 10217],
              document.schemaVersion == FeatureContract.schemaVersion,
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry.revision == "E16.features-primary-dotless.v1",
              document.draft.registry.digest.hex == "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2",
              document.draft.producer == .compatibilityCompiler(revision: "W16.B.TeX.features-dotless.v1") else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O3 requires its exact logical83/profile/producer and retained primary-dotless source context")
        }
        guard document.draft.sources.definitions.isEmpty else {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "O3 does not admit author definitions")
        }
        var atoms: [OpenTypeSemanticAtom] = []
        var delimiters: [OpenTypeSemanticDelimiter] = []
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        for node in document.draft.nodes {
            guard node.fontScope == nil, node.fontRecipe == nil, node.atomClassOverride == nil,
                  node.operatorIntent == nil, node.operatorNameAtom == nil, node.glueIntent == nil,
                  node.spaceIntent == nil, node.decorationIntent == nil,
                  node.generalizedFractionIntent == nil || Self.admitsFraction(node) else {
                throw unsupported(node, "Intent is outside finite O3 automatic fences and ruled O2 children")
            }
            if node.mathStyle != nil {
                switch node.kind {
                case .row, .group: break
                default: throw unsupported(node, "O3 math style requires an original row/group boundary")
                }
            }
            if let intent = node.delimiterIntent {
                guard case .atom(let text, .symbol, let cls, .normal) = node.kind,
                      cls == intent.atomClass, intent.side == .left || intent.side == .right,
                      cls == (intent.side == .left ? .open : .close),
                      case .automatic(_, let participates) = intent.size, participates,
                      let definition = intent.definition else {
                    throw unsupported(node, "O3 admits original participating automatic left/right endpoints only")
                }
                let logical = definition.logicalText.unicodeScalars
                guard logical.count <= 1,
                      logical.first.map({ OpenTypeMathContract.delimiterSemanticScalars.contains($0.value) }) ?? true,
                      text == (definition.logicalText.isEmpty ? "." : definition.logicalText) else {
                    throw unsupported(node, "Delimiter meaning is outside the finite original O3 logical14")
                }
                // One debit even for a null endpoint. Its real node/intent stays
                // present; nil is neither a dot scalar nor a fabricated glyph.
                try debitO3(&remaining, node: node)
                delimiters.append(try .init(nodeID: node.id, logicalScalar: logical.first?.value, intent: intent))
                continue
            }
            if let fence = node.fenceIntent {
                guard case .row(let children) = node.kind, children == [fence.left, fence.body, fence.right] else {
                    throw unsupported(node, "O3 fence must retain its original ordered endpoint/body row")
                }
            }
            switch node.kind {
            case .row, .group: break
            case .scripts(_, _, _, .side): break
            case .fraction:
                guard Self.admitsFraction(node) else {
                    throw unsupported(node, "Fraction intent is outside finite O3 ordinary ruled frac/dfrac/tfrac")
                }
            case .atom(let text, let role, let cls, let variant):
                let logical = node.coreText ?? text
                var values: [UInt32] = []
                if role == .number, cls == .ordinary, variant == .normal {
                    for scalar in logical.unicodeScalars {
                        guard (0x30...0x39).contains(scalar.value) else {
                            throw unsupported(node, "O3 number records preserve only original ordinary normal digits")
                        }
                        guard values.count < 16_384 else {
                            throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id, message: "O3 per-atom scalar payload budget exceeded")
                        }
                        try debitO3(&remaining, node: node); values.append(scalar.value)
                    }
                } else {
                    var input = logical.unicodeScalars.makeIterator()
                    guard let first = input.next(), input.next() == nil,
                          let value = Self.scalar(first.value, role: role, atomClass: cls, variant: variant) else {
                        throw unsupported(node, "Ordinary O3 atom is outside retained69; a delimiter needs original delimiter intent")
                    }
                    try debitO3(&remaining, node: node); values.append(value)
                }
                guard !values.isEmpty else { throw unsupported(node, "Empty ordinary O3 atom") }
                atoms.append(try .init(nodeID: node.id, scalars: values, atomClass: cls, variant: variant))
            default: throw unsupported(node, "Notation kind/attachment is outside finite O3")
            }
        }
        return try .init(document: document, semanticMap: map, producer: Self.delimiterProducer,
                         atoms: atoms, profile: .openTypeO3, delimiters: delimiters)
    }

    private func validateDelimiters(_ projection: OpenTypeSemanticProjection) throws -> OpenTypeSemanticProjection {
        guard projection.semanticMap == (try OpenTypeMathContract.semanticMapIdentity(for: .openTypeO3)),
              projection.producer == Self.delimiterProducer else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O3 semantic map/producer mismatch")
        }
        let expected = try projectDelimiters(projection.document)
        guard projection.atoms.count == expected.atoms.count,
              projection.delimiters.count == expected.delimiters.count else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "O3 semantic partitions differ from original notation")
        }
        for (actual, original) in zip(projection.atoms, expected.atoms) {
            guard actual == original else {
                throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: original.nodeID,
                                                message: "O3 ordinary scalar/intent differs from original logical atom")
            }
        }
        for (actual, original) in zip(projection.delimiters, expected.delimiters) {
            guard actual == original else {
                throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: original.nodeID,
                                                message: "O3 endpoint meaning/intent differs from original delimiter")
            }
        }
        return projection
    }

    private func debitO3(_ remaining: inout Int, node: NotationNode) throws {
        guard remaining > 0 else {
            throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id, message: "O3 semantic scalar/endpoint budget exceeded")
        }
        remaining -= 1
    }
}
