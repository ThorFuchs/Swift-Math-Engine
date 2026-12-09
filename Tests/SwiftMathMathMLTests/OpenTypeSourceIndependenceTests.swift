// B-owned source/Core checks. No native/reference outcome is inferred.
import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum O1SourceControls {
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B16.actual-source", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(text, registry: registry, mode: mode)) else {
            throw ContractError.invalid("Actual O1 worksheet source rejected: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W16.B.TeX.features-dotless.v1"))
        #expect(doc.draft.registry == registry.identity && doc.draft.sources.primary.text == text)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func export(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Actual O1 worksheet Core export unavailable")
        }
        #expect(bundle.notation == doc && bundle.resourceDependencies.isEmpty)
        #expect(bundle.stylesheetRevision == "W16.B.Core.features.v1")
        return bundle
    }
    static func hasMetadata(_ name: String, in doc: ValidatedNotationDocument) -> Bool {
        doc.draft.nodes.contains { node in
            switch name {
            case "fontScope": node.fontScope != nil
            case "fontRecipe": node.fontRecipe != nil
            case "atomClassOverride": node.atomClassOverride != nil
            case "operatorIntent": node.operatorIntent != nil
            case "operatorNameAtom": node.operatorNameAtom != nil
            case "fenceIntent": node.fenceIntent != nil
            case "delimiterIntent": node.delimiterIntent != nil
            case "spaceIntent": node.spaceIntent != nil
            case "glueIntent": node.glueIntent != nil
            case "decorationIntent": node.decorationIntent != nil
            case "generalizedFractionIntent": node.generalizedFractionIntent != nil
            default: false
            }
        }
    }
}

@Test func o1Worksheet105SourceCoreProjectionPositivesAreIndependentOfFonts() throws {
    // Exact sources/modes from the immutable W17 worksheet. These expectations
    // exercise owned source/semantic contracts; they assert no native pass.
    let cases: [(String, [MathMode])] = [
        ("A", [.inline]),
        ("B", [.inline]),
        ("C", [.inline]),
        ("D", [.inline]),
        ("E", [.inline]),
        ("F", [.inline]),
        ("G", [.inline]),
        ("H", [.inline]),
        ("I", [.inline]),
        ("J", [.inline]),
        ("K", [.inline]),
        ("L", [.inline]),
        ("M", [.inline]),
        ("N", [.inline]),
        ("O", [.inline]),
        ("P", [.inline]),
        ("Q", [.inline]),
        ("R", [.inline]),
        ("S", [.inline]),
        ("T", [.inline]),
        ("U", [.inline]),
        ("V", [.inline]),
        ("W", [.inline]),
        ("X", [.inline]),
        ("Y", [.inline]),
        ("Z", [.inline]),
        ("a", [.inline]),
        ("b", [.inline]),
        ("c", [.inline]),
        ("d", [.inline]),
        ("e", [.inline]),
        ("f", [.inline]),
        ("g", [.inline]),
        ("h", [.inline]),
        ("i", [.inline]),
        ("j", [.inline]),
        ("k", [.inline]),
        ("l", [.inline]),
        ("m", [.inline]),
        ("n", [.inline]),
        ("o", [.inline]),
        ("p", [.inline]),
        ("q", [.inline]),
        ("r", [.inline]),
        ("s", [.inline]),
        ("t", [.inline]),
        ("u", [.inline]),
        ("v", [.inline]),
        ("w", [.inline]),
        ("x", [.inline]),
        ("y", [.inline]),
        ("z", [.inline]),
        ("0", [.inline]),
        ("1", [.inline]),
        ("2", [.inline]),
        ("3", [.inline]),
        ("4", [.inline]),
        ("5", [.inline]),
        ("6", [.inline]),
        ("7", [.inline]),
        ("8", [.inline]),
        ("9", [.inline]),
        ("+", [.inline]),
        ("-", [.inline]),
        ("=", [.inline]),
        ("\\alpha", [.inline]),
        ("\\beta", [.inline]),
        ("\\gamma", [.inline]),
        ("\\theta", [.inline]),
        ("123", [.inline, .display]),
        ("a+b=c", [.inline, .display]),
        ("-x+y", [.inline, .display]),
        ("x^2", [.inline, .display]),
        ("x_i", [.inline, .display]),
        ("x_i^2", [.inline, .display]),
        ("x^{y^2}", [.inline, .display]),
        ("x_{i_j}", [.inline, .display]),
        ("x_{i_j}^{n^2}", [.inline, .display]),
        ("V_A", [.inline, .display]),
        ("x^f", [.inline, .display]),
        ("{x+y}_i^2", [.inline, .display]),
        ("\\alpha_1+\\beta^2=\\gamma_n", [.inline, .display]),
        ("h_i^2", [.inline, .display]),
        ("\\displaystyle x_i^2", [.inline, .display]),
        ("\\textstyle x_i^2", [.inline, .display]),
        ("\\scriptstyle x_i^2", [.inline, .display]),
        ("\\scriptscriptstyle x_i^2", [.inline, .display]),
    ]
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let projector = OpenTypeSemanticProjector()
    var calls = 0
    for (source, modes) in cases {
        for mode in modes {
            let doc = try O1SourceControls.compile(source, registry: registry, mode: mode)
            let original = try InspectionEncoding.encode(doc)
            let coreBefore = try O1SourceControls.export(doc, registry: registry)
            let projection = try projector.project(doc)
            #expect(try projector.validate(projection) == projection)
            #expect(projection.document == doc)
            #expect(try InspectionEncoding.encode(doc) == original)
            #expect(try O1SourceControls.export(projection.document, registry: registry) == coreBefore)
            #expect(projection.atoms.count == doc.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }.count)
            calls += 1
        }
    }
    #expect(cases.count == 87 && calls == 105)
}

@Test func o1WorksheetTenControlsKeepActualSourceAndProjectionBoundariesSeparate() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    for (source, code) in [(#"\text{hello}"#, Diagnostic.Code.unsupportedFeature),
                            ("x^", .invalidSyntax), ("x_{i", .invalidSyntax)] {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(O1SourceControls.request(source, registry: registry)) else {
            Issue.record("Expected actual current source rejection"); continue
        }
        #expect(errors.first?.code == code)
        #expect(errors.allSatisfy { $0.backend == .source })
        // No notation/Core/projection/native result exists for rejected source.
    }
    for source in [#"\frac{a}{b}"#, #"\hat{x}"#, #"\sqrt{x}"#, #"\sum_i^n"#,
                   #"\begin{matrix}a&b\\c&d\end{matrix}"#, #"\mathbf{x}"#, #"\omega"#] {
        let doc = try O1SourceControls.compile(source, registry: registry)
        _ = try O1SourceControls.export(doc, registry: registry)
        do {
            _ = try OpenTypeSemanticProjector().project(doc)
            Issue.record("Unsupported O1 intent must reject before a carrier")
        } catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .unsupportedFeature && failure.nodeID != nil)
        }
    }
}

@Test func o1ActualDigitGroupingGreekAndStyleOriginsRemainSourceBacked() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let digits = try O1SourceControls.compile("123", registry: registry)
    let numeric = digits.draft.nodes.filter { if case .atom(_, .number, _, _) = $0.kind { true } else { false } }
    // The current lexer/compiler emits three real number atoms; projection
    // preserves that grouping rather than assuming one source token/run.
    #expect(numeric.count == 3)
    let projected = try OpenTypeSemanticProjector().project(digits)
    #expect(projected.atoms.map(\.nodeID) == numeric.map(\.id))
    #expect(projected.atoms.map(\.scalars) == [[0x31], [0x32], [0x33]])
    for (source, expected) in [(#"\alpha"#, UInt32(0x1D6FC)), (#"\theta"#, UInt32(0x1D703)), ("h", UInt32(0x210E))] {
        let doc = try O1SourceControls.compile(source, registry: registry)
        let atom = try #require(doc.draft.nodes.first { if case .atom = $0.kind { true } else { false } })
        #expect(atom.origin.spans.count == 1 && atom.origin.spans[0].start == 0 && atom.origin.spans[0].end == source.utf8.count)
        #expect(try OpenTypeSemanticProjector().project(doc).atoms[0].scalars == [expected])
    }
    let styled = try O1SourceControls.compile(#"{\scriptstyle h_i^2}x"#, registry: registry)
    #expect(styled.draft.nodes.filter { $0.mathStyle == .script }.count == 1)
    #expect(try OpenTypeSemanticProjector().project(styled).document == styled)
}

@Test func o1All69ActualCompilerTuplesMatchExactSemanticContract() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let cases: [(String, UInt32)] = [
        ("A", UInt32(0x1D434)),
        ("B", UInt32(0x1D435)),
        ("C", UInt32(0x1D436)),
        ("D", UInt32(0x1D437)),
        ("E", UInt32(0x1D438)),
        ("F", UInt32(0x1D439)),
        ("G", UInt32(0x1D43A)),
        ("H", UInt32(0x1D43B)),
        ("I", UInt32(0x1D43C)),
        ("J", UInt32(0x1D43D)),
        ("K", UInt32(0x1D43E)),
        ("L", UInt32(0x1D43F)),
        ("M", UInt32(0x1D440)),
        ("N", UInt32(0x1D441)),
        ("O", UInt32(0x1D442)),
        ("P", UInt32(0x1D443)),
        ("Q", UInt32(0x1D444)),
        ("R", UInt32(0x1D445)),
        ("S", UInt32(0x1D446)),
        ("T", UInt32(0x1D447)),
        ("U", UInt32(0x1D448)),
        ("V", UInt32(0x1D449)),
        ("W", UInt32(0x1D44A)),
        ("X", UInt32(0x1D44B)),
        ("Y", UInt32(0x1D44C)),
        ("Z", UInt32(0x1D44D)),
        ("a", UInt32(0x1D44E)),
        ("b", UInt32(0x1D44F)),
        ("c", UInt32(0x1D450)),
        ("d", UInt32(0x1D451)),
        ("e", UInt32(0x1D452)),
        ("f", UInt32(0x1D453)),
        ("g", UInt32(0x1D454)),
        ("h", UInt32(0x210E)),
        ("i", UInt32(0x1D456)),
        ("j", UInt32(0x1D457)),
        ("k", UInt32(0x1D458)),
        ("l", UInt32(0x1D459)),
        ("m", UInt32(0x1D45A)),
        ("n", UInt32(0x1D45B)),
        ("o", UInt32(0x1D45C)),
        ("p", UInt32(0x1D45D)),
        ("q", UInt32(0x1D45E)),
        ("r", UInt32(0x1D45F)),
        ("s", UInt32(0x1D460)),
        ("t", UInt32(0x1D461)),
        ("u", UInt32(0x1D462)),
        ("v", UInt32(0x1D463)),
        ("w", UInt32(0x1D464)),
        ("x", UInt32(0x1D465)),
        ("y", UInt32(0x1D466)),
        ("z", UInt32(0x1D467)),
        ("0", UInt32(0x30)),
        ("1", UInt32(0x31)),
        ("2", UInt32(0x32)),
        ("3", UInt32(0x33)),
        ("4", UInt32(0x34)),
        ("5", UInt32(0x35)),
        ("6", UInt32(0x36)),
        ("7", UInt32(0x37)),
        ("8", UInt32(0x38)),
        ("9", UInt32(0x39)),
        ("+", UInt32(0x2B)),
        ("-", UInt32(0x2212)),
        ("=", UInt32(0x3D)),
        ("\\alpha", UInt32(0x1D6FC)),
        ("\\beta", UInt32(0x1D6FD)),
        ("\\gamma", UInt32(0x1D6FE)),
        ("\\theta", UInt32(0x1D703)),
    ]
    #expect(cases.count == 69)
    for (source, scalar) in cases {
        let doc = try O1SourceControls.compile(source, registry: registry)
        let projection = try OpenTypeSemanticProjector().project(doc)
        #expect(projection.atoms.count == 1 && projection.atoms[0].scalars == [scalar])
        #expect(projection.atoms[0].nodeID == doc.draft.root ||
            doc.draft.nodes.contains { $0.id == projection.atoms[0].nodeID })
    }
}

@Test func o1RealSourceCarrierRecomputationRejectsForgedValidMeaning() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let doc = try O1SourceControls.compile("x", registry: registry)
    let projector = OpenTypeSemanticProjector(), original = try projector.project(doc)
    let atom = try #require(original.atoms.first)
    let wrong = try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
        producer: original.producer, atoms: [try .init(nodeID: atom.nodeID,
            scalars: [0x1D466], atomClass: atom.atomClass, variant: atom.variant)])
    do {
        _ = try projector.validate(wrong)
        Issue.record("Model-valid y cannot attest the original x")
    } catch let failure as OpenTypeProjectionFailure {
        #expect(failure.code == .resourceMismatch && failure.nodeID == atom.nodeID)
    }
    let restored = try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: InspectionEncoding.encode(original))
    #expect(try projector.validate(restored) == original)
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
            producer: "unreviewed", atoms: original.atoms)
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
            producer: original.producer, atoms: original.atoms + original.atoms)
    }
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
            producer: original.producer, atoms: [])
    }
}

@Test func o1ActualCompiledContextAndPayloadCapsFailBeforeCarrier() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    guard case .compiled(let bounded) = try TeXCompiler(registry: registry).compile(
        O1SourceControls.request("123", registry: registry, budgets: .init(drawOperations: 2))) else {
        Issue.record("The source stage must remain separate from the native payload cap"); return
    }
    do {
        _ = try OpenTypeSemanticProjector().project(bounded)
        Issue.record("Three real atoms cannot fit the two-scalar projection budget")
    } catch let failure as OpenTypeProjectionFailure {
        #expect(failure.code == .resourceExhausted)
    }
    let old = try RegistrySnapshot.featuresPrimary()
    guard case .compiled(let oldDoc) = try TeXCompiler(registry: old).compile(
        O1SourceControls.request("x", registry: old)) else {
        Issue.record("The frozen primary compiler remains independently available"); return
    }
    do {
        _ = try OpenTypeSemanticProjector().project(oldDoc)
        Issue.record("An old primary source context cannot be relabelled as O1")
    } catch let failure as OpenTypeProjectionFailure {
        #expect(failure.code == .resourceMismatch)
    }
}

@Test func o1RealCompiledUnsupportedMetadataCannotDisappearInAScalarCarrier() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let projector = OpenTypeSemanticProjector()
    let cases: [(String, [String])] = [
        (#"\mathit{x}"#, ["fontScope", "fontRecipe"]),
        (#"\boldsymbol{+}"#, ["fontScope", "fontRecipe", "atomClassOverride"]),
        (#"\mathop{x}"#, ["operatorIntent"]),
        (#"\operatorname{abc}"#, ["operatorIntent", "operatorNameAtom"]),
        (#"\limsup"#, ["operatorIntent", "operatorNameAtom", "glueIntent"]),
        (#"\left(x\right)"#, ["fenceIntent"]),
        (#"\bigl("#, ["delimiterIntent"]),
        (#"\quad"#, ["spaceIntent"]),
        (#"\hat{x}"#, ["decorationIntent"]),
        (#"\dfrac{a}{b}"#, ["generalizedFractionIntent"])
    ]
    for (source, metadata) in cases {
        let doc = try O1SourceControls.compile(source, registry: registry)
        for name in metadata { #expect(O1SourceControls.hasMetadata(name, in: doc)) }
        let before = try O1SourceControls.export(doc, registry: registry)
        do {
            _ = try projector.project(doc)
            Issue.record("Known scalars must not erase unsupported source intent: \(source)")
        } catch let failure as OpenTypeProjectionFailure {
            #expect(failure.code == .unsupportedFeature && failure.nodeID != nil)
        }
        #expect(try O1SourceControls.export(doc, registry: registry) == before)
    }

    // This genuine compiled document has no atoms. Model coverage is complete
    // with zero records, but the retained space intent is still unsupported.
    let space = try O1SourceControls.compile(#"\quad"#, registry: registry)
    let scalarOnly = try OpenTypeSemanticProjection(document: space,
        semanticMap: OpenTypeMathContract.semanticMapIdentity,
        producer: OpenTypeSemanticProjector.producer, atoms: [])
    do {
        _ = try projector.validate(scalarOnly)
        Issue.record("An empty complete scalar carrier cannot attest space intent")
    } catch let failure as OpenTypeProjectionFailure {
        #expect(failure.code == .unsupportedFeature)
    }
    let next = try O1SourceControls.compile("x", registry: registry)
    #expect(try projector.project(next).atoms[0].scalars == [0x1D465])
}

@Test func o1RealNumericGroupingPayloadForgeryAndExactBudgetBoundary() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let projector = OpenTypeSemanticProjector()
    let doc = try O1SourceControls.compile("123", registry: registry)
    let original = try projector.project(doc)
    let first = try #require(original.atoms.first)
    #expect(original.atoms.count == 3 && original.atoms.allSatisfy { $0.scalars.count == 1 })

    // A legitimate record order is not tree order. The retained document owns
    // structure; the carrier's records join by the original real NodeIDs.
    let reordered = try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
        producer: original.producer, atoms: Array(original.atoms.reversed()))
    #expect(try projector.validate(reordered) == reordered)
    let forgedRun = try original.atoms.map { atom in
        try OpenTypeSemanticAtom(nodeID: atom.nodeID,
            scalars: atom.nodeID == first.nodeID ? [0x31, 0x32] : atom.scalars,
            atomClass: atom.atomClass, variant: atom.variant)
    }
    let wrong = try OpenTypeSemanticProjection(document: doc, semanticMap: original.semanticMap,
        producer: original.producer, atoms: forgedRun)
    do {
        _ = try projector.validate(wrong)
        Issue.record("A Model-valid numeric run cannot replace original source grouping")
    } catch let failure as OpenTypeProjectionFailure {
        #expect(failure.code == .resourceMismatch && failure.nodeID == first.nodeID)
    }

    guard case .compiled(let exact) = try TeXCompiler(registry: registry).compile(
        O1SourceControls.request("123", registry: registry, budgets: .init(drawOperations: 3))) else {
        Issue.record("Expected real source compilation at the exact projection cap"); return
    }
    #expect(try projector.project(exact).atoms.flatMap(\.scalars) == [0x31, 0x32, 0x33])
    guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(
        O1SourceControls.request("123", registry: registry, budgets: .init(tokens: 2))) else {
        Issue.record("Source token exhaustion must precede projection"); return
    }
    #expect(errors.first?.code == .resourceExhausted && errors.allSatisfy { $0.backend == .source })
    #expect(throws: ContractError.self) {
        try OpenTypeSemanticAtom(nodeID: first.nodeID, scalars: Array(repeating: 0x31, count: 16_385),
            atomClass: first.atomClass, variant: first.variant)
    }
    #expect(try projector.validate(original) == original)
    #expect(try O1SourceControls.export(original.document, registry: registry).notation == doc)
}
