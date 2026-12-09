import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation

private func w23ProjectionDocument(_ text: String, mode: MathMode = .display,
                                   budgets: EngineBudgets = .init(), old: Bool = false) throws -> ValidatedNotationDocument {
    let registry = try old ? RegistrySnapshot.featuresPrimaryDotless() : RegistrySnapshot.w23CommonSource()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "B22.projection", revision: 1),
        text: text, profile: registry.manifest.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
    guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
        throw ContractError.invalid("Expected actual compiled projection witness: " + text)
    }
    return document
}
private func w23Project(_ document: ValidatedNotationDocument) throws -> OpenTypeSemanticProjection {
    try OpenTypeSemanticProjector().project(document, profile: .openTypeW23)
}

@Test func w23PublicProjectionBindsOriginalCommonTreeAndRecomputesLogicalUnicode() throws {
    let document = try w23ProjectionDocument(#"x+\alpha+\varGamma+\leq+(y)[z],\ldots"#)
    let projection = try w23Project(document)
    #expect(projection.document == document)
    #expect(try InspectionEncoding.encode(projection.document) == InspectionEncoding.encode(document))
    #expect(projection.profile == .openTypeW23 && projection.producer == W23Contract.openTypeProjectionProducer)
    #expect(projection.semanticMap == (try OpenTypeW23Contract.logicalMapIdentity))
    #expect(projection.atoms.allSatisfy { $0.selection == projection.semanticMap })
    let scalars = projection.atoms.flatMap(\.scalars)
    #expect(scalars.contains(0x1D465) && scalars.contains(0x1D6FC) && scalars.contains(0x1D6E4))
    #expect(scalars.contains(0x28) && scalars.contains(0x29) && scalars.contains(0x5B) && scalars.contains(0x5D))
    #expect(projection.delimiters.isEmpty) //plain brackets never acquire fence ownership
    #expect(try OpenTypeSemanticProjector().validate(projection) == projection)
}

@Test func w23PublicProjectionRetainsAllEightOriginalAtomClasses() throws {
    let source = try w23ProjectionDocument("x")
    let tuples: [(String, AtomClass)] = [("x", .ordinary), ("+", .binary), ("=", .relation), ("(", .open),
        (")", .close), (",", .punctuation), ("…", .inner), ("∑", .operator)]
    // Deliberate structural unit inputs; this is not eight source/native passes.
    let origin = source.draft.nodes.first!.origin
    var nodes = tuples.enumerated().map { i, tuple in
        NotationNode(id: .init(rawValue: UInt32(i + 1)), kind: .atom(text: tuple.0, role: .symbol,
            atomClass: tuple.1, variant: .normal), origin: origin)
    }
    let root = NodeID(rawValue: UInt32(tuples.count + 1))
    nodes.append(.init(id: root, kind: .row(nodes.map(\.id)), origin: origin))
    let doc = try ValidatedNotationDocument(.init(sources: source.draft.sources, registry: source.draft.registry,
        mode: source.draft.mode, producer: source.draft.producer, root: root, nodes: nodes,
        atomContractRevision: FeatureContract.revision))
    let projection = try w23Project(doc)
    #expect(projection.atoms.map(\.atomClass) == tuples.map { $0.1 })
    #expect(projection.atoms.map(\.scalars) == tuples.map { $0.0.unicodeScalars.map(\.value) })
    #expect(projection.document == doc)
}

@Test func w23PublicProjectionRetainsIndexedRadicalsAndOperatorStylesControlsAndScripts() throws {
    for text in [#"\sqrt[3]{\frac{\alpha}{\sqrt{x_i}}}"#,
                 #"\sum_{i=0}^{n}i+\prod\nolimits_j^n x+\int\limits_0^1 x"#,
                 #"{\scriptstyle\sum\limits_i^n x}+{\displaystyle\int\nolimits_0^1 y}"#] {
        for mode in [MathMode.inline, .display] {
            let document = try w23ProjectionDocument(text, mode: mode), projection = try w23Project(document)
            #expect(projection.document == document && projection.document.draft.sources == document.draft.sources)
            #expect(projection.document.draft.nodes == document.draft.nodes)
            for node in document.draft.nodes {
                if case .largeOperator = node.kind {
                    let record = try #require(projection.atoms.first { $0.nodeID == node.id })
                    #expect(record.atomClass == .operator && record.variant == .normal)
                    #expect(record.scalars == node.operatorIntent?.definition?.logicalText.unicodeScalars.map(\.value))
                }
            }
            #expect(try OpenTypeSemanticProjector().validate(projection) == projection)
        }
    }
}

@Test func w23PublicProjectionKeepsFixedMiddleAutomaticAndNullDelimiterIntent() throws {
    for text in [#"\left.\sqrt{x}\middle|y\right)"#, #"\Bigl(\frac{x}{y}\Bigr)"#,
                 #"\left\uparrow x\right\Downarrow"#] {
        let document = try w23ProjectionDocument(text), projection = try w23Project(document)
        let originals = document.draft.nodes.filter { $0.delimiterIntent != nil }
        #expect(projection.delimiters.map(\.nodeID) == originals.map(\.id))
        #expect(projection.delimiters.map(\.intent) == originals.compactMap(\.delimiterIntent))
        for (record, original) in zip(projection.delimiters, originals) {
            #expect(record.selection == projection.semanticMap)
            #expect(record.logicalScalar == original.delimiterIntent?.definition?.logicalText.unicodeScalars.first?.value)
        }
        #expect(projection.document == document)
        #expect(try OpenTypeSemanticProjector().validate(projection) == projection)
    }
    let null = try w23Project(w23ProjectionDocument(#"\left.x\right)"#))
    #expect(null.delimiters.first?.logicalScalar == nil)
}

@Test func w23PublicProjectionRejectsAllowedButIncorrectScalarsAndIncompleteOrReorderedPartitions() throws {
    let projection = try w23Project(w23ProjectionDocument("xy"))
    let first = try #require(projection.atoms.first)
    let different = try OpenTypeSemanticAtom(nodeID: first.nodeID, scalars: [0x1D467],
        atomClass: first.atomClass, variant: first.variant, selection: projection.semanticMap)
    var replaced = projection.atoms; replaced[0] = different
    let forged = try OpenTypeSemanticProjection(document: projection.document, semanticMap: projection.semanticMap,
        producer: projection.producer, atoms: replaced, profile: .openTypeW23)
    #expect(throws: OpenTypeProjectionFailure.self) { try OpenTypeSemanticProjector().validate(forged) }
    for atoms in [Array(projection.atoms.dropLast()), projection.atoms.reversed().map { $0 }, projection.atoms + [first]] {
        #expect(throws: ContractError.self) {
            try OpenTypeSemanticProjection(document: projection.document, semanticMap: projection.semanticMap,
                producer: projection.producer, atoms: atoms, profile: .openTypeW23)
        }
    }
    let fences = try w23Project(w23ProjectionDocument(#"\left(x\right)"#))
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: fences.document, semanticMap: fences.semanticMap,
            producer: fences.producer, atoms: fences.atoms, profile: .openTypeW23,
            delimiters: fences.delimiters.reversed().map { $0 })
    }
}

@Test func w23PublicProjectionRefusesOldSourceRestampingAndPreservesHistoricalPath() throws {
    let old = try w23ProjectionDocument(#"\frac{x}{y_i}"#, old: true)
    let projector = OpenTypeSemanticProjector(), historical = try projector.project(old, profile: .openTypeO2)
    let bytes = try InspectionEncoding.encode(historical)
    #expect(throws: OpenTypeProjectionFailure.self) { try w23Project(old) }
    let common = try w23ProjectionDocument("x")
    #expect(throws: OpenTypeProjectionFailure.self) { try projector.project(common, profile: .openTypeO2) }
    #expect(try InspectionEncoding.encode(projector.project(old, profile: .openTypeO2)) == bytes)
}

@Test func w23PublicProjectionBudgetRefusalDoesNotLeakIntoTheNextCall() throws {
    let projector = OpenTypeSemanticProjector(), valid = try w23ProjectionDocument("x+y")
    let before = try InspectionEncoding.encode(w23Project(valid))
    let small = try w23ProjectionDocument("1234", budgets: .init(drawOperations: 1))
    do { _ = try w23Project(small); Issue.record("Expected finite scalar exhaustion") }
    catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .resourceExhausted) }
    #expect(try InspectionEncoding.encode(projector.project(valid, profile: .openTypeW23)) == before)
}

@Test func w23PublicProjectionKeepsCurrentSelectedDataGapsExplicit() throws {
    // Dependency controls, not native coverage. The current v1 envelope lacks
    // 1D6A4/1D6A5; never coerce upright.
    for text in [#"\imath"#, #"\jmath"#] {
        let document = try w23ProjectionDocument(text)
        do { _ = try w23Project(document); Issue.record("Pending shared semantic data was bypassed") }
        catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .unsupportedFeature && failure.nodeID != nil)
        }
    }
}

@Test func w23PublicProjectionUsesExactSelectedFontRecipesAndOriginalLogicalText() throws {
    for text in [#"\mathbf{A0}+\boldsymbol{\alpha}+\boldsymbol{x}"#, #"\mathit{A}+\mathbb{R}+\mathfrak{H}"#,
                 #"\mathcal{H}+\mathscr{L}+\mathsf{A}+\mathsfit{x}+\mathtt{0}"#,
                 #"𝒜+ℋ+𝔄+𝟶+\Bbbk"#, #"\mathbf{\mathit{A}}+\mathbf{𝒜}"#,
                 #"\mathrm{\alpha}+\mathbf{+}"#] {
        for mode in [MathMode.inline, .display] {
            let document = try w23ProjectionDocument(text, mode: mode), projection = try w23Project(document)
            #expect(projection.document == document && projection.document.draft.nodes == document.draft.nodes)
            let resolved = document.draft.nodes.filter { $0.fontRecipe != nil }
            #expect(!resolved.isEmpty)
            for node in resolved {
                let recipe = try #require(node.fontRecipe)
                #expect(W23Contract.admitsSelectedFontRecipe(recipe))
                let actual = try #require(projection.atoms.first { $0.nodeID == node.id })
                #expect(actual.scalars == recipe.logicalText.unicodeScalars.map(\.value))
                // No second styling from the original atom variant; recipe
                // logicalText already encodes the resolved alphabet/weight.
                if case .atom(_, _, let cls, let variant) = node.kind {
                    #expect(actual.atomClass == cls && actual.variant == variant)
                }
            }
            #expect(try OpenTypeSemanticProjector().validate(projection) == projection)
        }
    }
}

@Test func w23PublicProjectionRejectsGloballyValidButUnselectedRecipeClaims() throws {
    let original = try w23ProjectionDocument("x")
    let recipe = try #require(FontStyleContract.recipes.first { !W23Contract.selectedFontRecipeIDs.contains($0.id) })
    #expect(FontStyleContract.admits(recipe) && !W23Contract.admitsSelectedFontRecipe(recipe))
    // Adversarial structural fixture only; never a positive compiled-source or
    // native witness. Structural/global validation must not grant source membership.
    let originalLeaf = try #require(original.draft.nodes.first)
    let node = NotationNode(id: .init(rawValue: 0), kind: .atom(text: recipe.physicalText,
        role: recipe.source.role, atomClass: recipe.source.atomClass, variant: recipe.source.variant),
        origin: originalLeaf.origin, fontRecipe: recipe)
    let fixture = try ValidatedNotationDocument(.init(sources: original.draft.sources, registry: original.draft.registry,
        mode: original.draft.mode, producer: original.draft.producer, root: node.id, nodes: [node],
        atomContractRevision: FeatureContract.revision))
    do { _ = try w23Project(fixture); Issue.record("Global recipe table was silently used as selected authority") }
    catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .resourceMismatch && failure.nodeID == node.id) }
}

@Test func w23PublicProjectionRefusesResolvedStyleThatTheLogicalScalarCannotCarry() throws {
    for text in [#"\boldsymbol{+}"#, #"\mathit{0}"#, #"\mathfrak{0}"#, #"\mathtt{\Gamma}"#] {
        let document = try w23ProjectionDocument(text)
        let recipe = try #require(document.draft.nodes.compactMap(\.fontRecipe).first)
        #expect(W23Contract.admitsSelectedFontRecipe(recipe))
        do { _ = try w23Project(document); Issue.record("Resolved styled face intent was silently dropped") }
        catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .unsupportedFeature && failure.message.contains(recipe.id))
        }
    }
    // Upstream's resolved regular '+' under mathbf intentionally ignores the
    // alphabet. The real recipe, rather than the wrapper spelling, decides it.
    let regular = try w23Project(w23ProjectionDocument(#"\mathbf{+}"#))
    #expect(regular.atoms.flatMap(\.scalars) == [0x2B])
}
