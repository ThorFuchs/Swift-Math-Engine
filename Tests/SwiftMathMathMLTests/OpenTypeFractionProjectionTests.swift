// B17 source/Core/projection controls only. No native execution assertion.
import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum O2Source {
    static func compile(_ text: String, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let source = SourceDocument(key: .init(documentID: "B17.O2", revision: 1), text: text, profile: .katex019)
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode, budgets: budgets)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("Expected actual existing primary-dotless source: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W16.B.TeX.features-dotless.v1"))
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument) throws -> CoreExportBundle {
        let exporter = CoreExporter(registry: try .featuresPrimaryDotless(), middleSpacing: .classlessMiddle)
        guard case .exported(let result) = try exporter.export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Expected independently valid primary Core")
        }
        #expect(result.notation == doc && result.resourceDependencies.isEmpty)
        #expect(result.stylesheetRevision == "W16.B.Core.features.v1")
        return result
    }
}

@Test func o2RealFracDfracTfracNestedEmptyAndStyleSourceRetainsCore() throws {
    let sources = [#"\frac{a}{b}"#, #"\dfrac{a}{b}"#, #"\tfrac{a}{b}"#,
        #"\frac{}{b}"#, #"\frac{a}{}"#, #"\frac{}{}"#, #"\dfrac{}{}"#, #"\tfrac{}{}"#,
        #"\frac{\frac{a}{b}}{\frac{c}{d}}"#, #"\dfrac{\tfrac{a}{b}}{\frac{c}{d}}"#,
        #"x^{\frac{a}{b}}"#, #"{\frac{a}{b}}_i^2"#, #"\frac{x_i}{y^2}"#,
        #"\frac{\alpha+\beta}{h^2}"#, #"\displaystyle\frac{a}{b}"#,
        #"\textstyle\frac{a}{b}"#, #"\scriptstyle\frac{a}{b}"#, #"\scriptscriptstyle\frac{a}{b}"#]
    let projector = OpenTypeSemanticProjector()
    for source in sources {
        for mode in [MathMode.inline, .display] {
            let doc = try O2Source.compile(source, mode: mode), before = try O2Source.core(doc)
            let projected = try projector.project(doc, profile: .openTypeO2)
            #expect(projected.profile == .openTypeO2 && projected.producer == "W18.B.OpenType.fractions.v1")
            #expect(projected.document == doc)
            #expect(try projector.validate(projected) == projected)
            #expect(try O2Source.core(projected.document) == before)
            let realAtoms = doc.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }
            #expect(projected.atoms.map(\.nodeID) == realAtoms.map(\.id))
            for node in projected.document.draft.nodes { try doc.draft.sources.validate(node.origin) }
        }
    }
    let empty = try projector.project(O2Source.compile(#"\frac{}{}"#), profile: .openTypeO2)
    #expect(empty.atoms.isEmpty)
    #expect(empty.document.draft.nodes.contains { if case .fraction = $0.kind { true } else { false } })
}

@Test func o2FiniteBoundaryDoesNotBroadenO1OrForceNewSourceSyntax() throws {
    let projector = OpenTypeSemanticProjector()
    for profile in [LayoutProfile.openTypeO1, .openTypeO1V2] {
        do {
            _ = try projector.project(O2Source.compile(#"\frac{a}{b}"#), profile: profile)
            Issue.record("O1 fraction capability must remain closed")
        } catch let error as OpenTypeProjectionFailure { #expect(error.code == .unsupportedFeature) }
    }
    for source in [#"\binom{a}{b}"#, #"\dbinom{a}{b}"#, #"\tbinom{a}{b}"#,
                   #"\sqrt{x}"#, #"\hat{x}"#, #"\sum_i^n"#, #"\begin{matrix}a&b\end{matrix}"#,
                   #"\mathbf{x}"#, #"\omega"#] {
        let doc = try O2Source.compile(source), before = try O2Source.core(doc)
        do {
            _ = try projector.project(doc, profile: .openTypeO2)
            Issue.record("Unsupported O2 subtree cannot acquire a partial carrier")
        } catch let error as OpenTypeProjectionFailure {
            #expect(error.code == .unsupportedFeature && error.nodeID != nil)
        }
        #expect(try O2Source.core(doc) == before)
    }
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    for source in [#"\cfrac{a}{b}"#, #"\genfrac{}{}{}{9}{a}{b}"#, #"a\over b"#] {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "B17.O2-source-boundary", revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: .display)
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(request) else {
            Issue.record("Existing source selector must not expand for O2"); continue
        }
        #expect(diagnostics.first?.code == .unsupportedFeature)
    }
}

@Test func o2ExplicitProfileWireProducerAndForgedScalarStayBound() throws {
    let doc = try O2Source.compile("x"), projector = OpenTypeSemanticProjector()
    let legacy = try projector.project(doc)
    #expect(try InspectionEncoding.encode(legacy) == InspectionEncoding.encode(projector.project(doc, profile: .openTypeO1)))
    let legacyJSON = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(legacy)) as? [String: Any])
    #expect(legacyJSON["profile"] == nil)
    for profile in [LayoutProfile.openTypeO1V2, .openTypeO2] {
        let value = try projector.project(doc, profile: profile)
        let object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(value)) as? [String: Any])
        #expect(object["profile"] as? String == profile.rawValue)
        #expect(try projector.validate(JSONDecoder().decode(OpenTypeSemanticProjection.self,
            from: InspectionEncoding.encode(value))) == value)
    }
    let original = try projector.project(doc, profile: .openTypeO2), atom = try #require(original.atoms.first)
    let forged = try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
        producer: original.producer, atoms: [try .init(nodeID: atom.nodeID, scalars: [0x1D466],
            atomClass: atom.atomClass, variant: atom.variant)], profile: .openTypeO2)
    #expect(throws: OpenTypeProjectionFailure.self) { try projector.validate(forged) }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
            producer: OpenTypeSemanticProjector.producer, atoms: original.atoms, profile: .openTypeO2)
    }
    #expect(throws: OpenTypeProjectionFailure.self) { try projector.project(doc, profile: .openTypeV1) }
}

@Test func o2BudgetAndFailureAttributionUseOnlyOriginalValidatedNodes() throws {
    let projector = OpenTypeSemanticProjector()
    let bounded = try O2Source.compile(#"\frac{12}{3}"#, budgets: .init(drawOperations: 2))
    do {
        _ = try projector.project(bounded, profile: .openTypeO2)
        Issue.record("All fraction atom payloads share the original request budget")
    } catch let error as OpenTypeProjectionFailure {
        #expect(error.code == .resourceExhausted && error.nodeID != nil)
    }
    let nested = try O2Source.compile(#"\frac{x}{\sqrt{y}}"#)
    do {
        _ = try projector.project(nested, profile: .openTypeO2)
        Issue.record("Nested radical remains semantic unsupported")
    } catch let error as OpenTypeProjectionFailure {
        let id = try #require(error.nodeID), node = try #require(nested.draft.nodes.first { $0.id == id })
        #expect(error.code == .unsupportedFeature)
        #expect(node.origin.spans.allSatisfy { $0.source == nested.draft.sources.primary.key })
        #expect(try nested.draft.sources.primary.slice(node.origin.spans[0]) == #"\sqrt{y}"#)
    }
    let source = SourceDocument(key: .init(documentID: "B17.legacy-context", revision: 1), text: "x", profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: RegistrySnapshot.firstSliceIdentity, mode: .inline)
    guard case .compiled(let old) = try TeXCompiler().compile(request) else {
        Issue.record("Expected actual legacy source control"); return
    }
    do {
        _ = try projector.project(old, profile: .openTypeO2)
        Issue.record("Legacy context cannot be relabelled")
    } catch let error as OpenTypeProjectionFailure {
        #expect(error.code == .resourceMismatch && error.nodeID == nil)
    }
    #expect(try projector.validate(projector.project(O2Source.compile(#"\frac{a}{b}"#), profile: .openTypeO2)).profile == .openTypeO2)
}
