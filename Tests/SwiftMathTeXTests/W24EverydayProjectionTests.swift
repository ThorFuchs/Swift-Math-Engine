import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

private func projectedEveryday(_ text: String, mode: MathMode = .display,
                               budgets: EngineBudgets = .init()) throws -> OpenTypeSemanticProjection {
    let registry = try RegistrySnapshot.w24EverydaySource()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "W24.projection", revision: 1),
        text: text, profile: W24Contract.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
    let outcome = try TeXCompiler(registry: registry).compile(request)
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("Expected W24 source before public projection: "
            + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    let projection = try OpenTypeSemanticProjector().project(document, profile: .openTypeW24)
    #expect(projection.document == document)
    return projection
}

@Test func w24PublicProjectionRetainsCanonicalRelationsAndIntrinsicAlpha() throws {
    // Requires E's actual map/DTO release. No private union or old-card stamp.
    for mode in [MathMode.inline, .display] {
        let projection = try projectedEveryday(#"𝛼\neq x\notin A"#, mode: mode)
        #expect(projection.profile == .openTypeW24)
        #expect(projection.producer == W24Contract.openTypeProjectionProducer)
        #expect(projection.semanticMap == (try OpenTypeMathContract.semanticMapIdentity(for: .openTypeW24)))
        let values = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        for node in projection.document.draft.nodes {
            if let intent = node.negatedRelationIntent {
                let atom = try #require(values[node.id])
                #expect(atom.scalars == intent.kind.logicalText.unicodeScalars.map(\.value))
                #expect(atom.atomClass == .relation && atom.variant == .normal)
            }
            if node.fontRecipe?.id == W24Contract.intrinsicAlphaRecipeID {
                #expect(values[node.id]?.scalars == [0x1D6FC])
            }
        }
        #expect(try OpenTypeSemanticProjector().validate(projection) == projection)
    }
}

@Test func w24PublicProjectionPreservesNamedBodyLimitsGlueAndEffectiveScopes() throws {
    // The operator owns its controls/scripts inside the explicit font scope.
    let text = #"\boldsymbol{\sin}+\mathit{\lim\limits_i^n}+\operatorname*{r-*}\nolimits_i A+\int_0^1 f(x)\,dx"#
    for mode in [MathMode.inline, .display] {
        let projection = try projectedEveryday(text, mode: mode)
        let document = projection.document, nodes = document.draft.nodes
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        let sin = try #require(nodes.first { $0.operatorIntent?.definitionID == #"\sin"# })
        let lim = try #require(nodes.first { $0.operatorIntent?.definitionID == #"\lim"# })
        #expect(atoms[sin.id]?.scalars == [0x1D42C, 0x1D422, 0x1D427])
        #expect(atoms[lim.id]?.scalars == [0x6C, 0x69, 0x6D])
        #expect(lim.operatorIntent?.controls.map(\.kind) == [.limits])
        #expect(lim.operatorIntent?.usesLimits(in: mode == .display ? .display : .text) == true)
        #expect(nodes.contains { node in
            if case .scripts(let base, let lower, let upper, .operatorDefault) = node.kind {
                return base == lim.id && lower != nil && upper != nil
            }
            return false
        })
        let spaces = nodes.filter { $0.spaceIntent != nil }
        #expect(spaces.count == 1 && spaces.first?.spaceIntent == .thinMu)
        let space = try #require(spaces.first), span = try #require(space.origin.spans.first)
        #expect(space.glueIntent == nil && space.origin.recipeID == AuthoringContract.spaceRecipeID)
        #expect(try document.draft.sources.primary.slice(span) == #"\,"#)
        let owner = try #require(nodes.first { $0.operatorIntent?.definitionID == #"\operatorname*"# })
        #expect(owner.operatorIntent?.controls.map(\.kind) == [.nolimits])
        let leaves = nodes.filter { $0.operatorNameAtom?.owner == owner.id }
        #expect(leaves.count == 3)
        #expect(leaves.flatMap { atoms[$0.id]?.scalars ?? [] } == [0x72, 0x2D, 0x2A])
        #expect(document.draft.sources.primary.text.utf8.elementsEqual(text.utf8))
        #expect(try OpenTypeSemanticProjector().validate(projection).document == document)
    }
}

@Test func w24PublicProjectionRejectsForeignContextAndGeneralText() throws {
    let registry = try RegistrySnapshot.w23CommonSource()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "W24.old", revision: 1),
        text: "x", profile: W23Contract.sourceProfile)), registry: registry.identity, mode: .display)
    guard case .compiled(let old) = try TeXCompiler(registry: registry).compile(request) else {
        throw ContractError.invalid("Missing old-context control")
    }
    do {
        _ = try OpenTypeSemanticProjector().project(old, profile: .openTypeW24)
        Issue.record("New projection accepted a frozen source tuple")
    } catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .resourceMismatch) }
    let current = try RegistrySnapshot.w24EverydaySource()
    let textRequest = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "W24.typed-text", revision: 1),
        text: "hello", profile: W24Contract.sourceProfile)), registry: current.identity, mode: .display)
    var builder = NotationBuilder(request: textRequest)
    let node = try builder.append(.atom(text: "hello", role: .text, atomClass: .ordinary, variant: .normal),
        origin: .init(spans: [textRequest.sources.primary.span(0..<5)]))
    let document = try builder.finalize(root: node, compilerRevision: W24Contract.compilerProducer,
        atomContractRevision: FeatureContract.revision)
    do {
        _ = try OpenTypeSemanticProjector().project(document, profile: .openTypeW24)
        Issue.record("Operator-name support admitted general text")
    } catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .unsupportedFeature) }
}

@Test func w24PublicProjectionRefusesForgedLogicalPayloadAndRecordOrder() throws {
    let original = try projectedEveryday(#"\sin x\neq y"#)
    let first = try #require(original.atoms.first)
    let changed = try OpenTypeSemanticAtom(nodeID: first.nodeID, scalars: [0x63], atomClass: first.atomClass,
        variant: first.variant, selection: original.semanticMap)
    var altered = original.atoms; altered[0] = changed
    for records in [altered, Array(original.atoms.reversed())] {
        let candidate: OpenTypeSemanticProjection
        do {
            candidate = try .init(document: original.document, semanticMap: original.semanticMap,
                producer: original.producer, atoms: records, profile: original.profile, delimiters: original.delimiters)
        } catch is ContractError { continue } // Constructor refusal is also a valid negative boundary.
        do {
            _ = try OpenTypeSemanticProjector().validate(candidate)
            Issue.record("Forged logical meaning/order survived source recomputation")
        } catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .resourceMismatch) }
    }
    #expect(try OpenTypeSemanticProjector().validate(original) == original)
}

@Test func w24PublicProjectionKeepsScalarBudgetFailureSeparateAndRecovers() throws {
    let original = try projectedEveryday(#"\operatorname{rank} x"#)
    do {
        _ = try projectedEveryday(#"\operatorname{rank} x"#, budgets: .init(drawOperations: 2))
        Issue.record("Name payload exceeded aggregate semantic budget")
    } catch let failure as OpenTypeProjectionFailure { #expect(failure.code == .resourceExhausted) }
    #expect(try projectedEveryday(#"\operatorname{rank} x"#) == original)
}
