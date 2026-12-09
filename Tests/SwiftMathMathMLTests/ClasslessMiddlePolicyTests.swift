import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum MiddlePolicyChecks {
    static func sha(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        id: String = "B11.Core.policy", budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("Classless control source rejected: " + source)
        }
        return doc
    }
    static func export(_ doc: ValidatedNotationDocument, _ exporter: CoreExporter) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try exporter.export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Classless control Core rejected")
        }
        return bundle
    }
    static func mu(_ xml: XMLDocument) throws -> [Int] {
        try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-tex-mu]").map {
            Int(($0 as! XMLElement).sm02Attribute(forName: "data-tex-mu")!.stringValue!)!
        }
    }
    static func nextMu(_ element: XMLElement, offset: Int) -> Int? {
        guard let parent = element.parent, let children = parent.children,
              let position = children.firstIndex(where: { $0 === element }),
              children.indices.contains(position + offset), let next = children[position + offset] as? XMLElement else { return nil }
        return next.sm02Attribute(forName: "data-tex-mu")?.stringValue.flatMap(Int.init)
    }
}

@Test func classlessMiddleDefaultBundlesRetainExactHistoricalBytes() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters()
    let implicit = CoreExporter(registry: registry), explicit = CoreExporter(registry: registry, middleSpacing: .legacyRelations)
    let selected = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    #expect(implicit.middleSpacing == .legacyRelations && selected.middleSpacing == .classlessMiddle)
    #expect(implicit.producerRevision == "W10.B.Core.opdelim.v1" && selected.producerRevision == "W12.B.Core.middle.v2")
    // Original D09 entire-bundle inspection hashes, independently preserved in B11.
    // Source document keys/modes are retained; these are native-source conservation controls.
    let historical = [
        (#"\displaystyle \left(a\middle|b\middle\Vert c\right]"#, MathMode.inline, "50101107331a6d62c495de3775a3ba5de9aaf0c716a1c8b287126794ffed281e"),
        (#"\displaystyle \left(a\middle|b\middle\Vert c\right]"#, .display, "03a6cf288c91e52fd4b391edfe28bd319f24ace02e52c5b962ad71da74af48b7"),
        (#"\textstyle \left(a\middle|b\middle\Vert c\right]"#, .inline, "c6aa0b648e4c628d8782438a1d2d03109620ae00979101b13c21cecc2236ec31"),
        (#"\textstyle \left(a\middle|b\middle\Vert c\right]"#, .display, "06f0276dce3cf352efd91fe825fc3ca2149abb3af9cfc8c29f522ab7b437b1df")]
    for (source, mode, hash) in historical {
        let id = "D09.Combined." + MiddlePolicyChecks.sha(Data(source.utf8)) + "." + mode.rawValue
        let doc = try MiddlePolicyChecks.compile(source, registry, mode, id: id)
        let old = try MiddlePolicyChecks.export(doc, implicit), same = try MiddlePolicyChecks.export(doc, explicit)
        #expect(try InspectionEncoding.encode(old) == InspectionEncoding.encode(same))
        #expect(try MiddlePolicyChecks.sha(InspectionEncoding.encode(old)) == hash)
        #expect(try MiddlePolicyChecks.mu(XMLDocument(xmlString: old.markup)) == [5,5,5,5])
        let new = try MiddlePolicyChecks.export(doc, selected)
        #expect(new.notation == old.notation && new.coreSnapshot == old.coreSnapshot)
        #expect(new.stylesheetRevision == CoreExporter.classlessMiddleRevision)
        #expect(try MiddlePolicyChecks.mu(XMLDocument(xmlString: new.markup)).isEmpty)
    }
}

@Test func classlessMiddleBoundaryPreservesBinaryClassAndExactEdge() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters(), exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    for mode in [MathMode.inline, .display] {
        for (source, before) in [(#"\left(a\middle|+b\right)"#, false), (#"\left(a+\middle|b\right)"#, true),
                                 (#"\left(\middle|+b\right)"#, false), (#"\left(a+\middle|\right)"#, true)] {
            for script in [false, true] {
                let text = script ? #"{\scriptstyle"# + source + "}" : source
                let bundle = try MiddlePolicyChecks.export(MiddlePolicyChecks.compile(text, registry, mode), exporter)
                let xml = try XMLDocument(xmlString: bundle.markup)
                #expect(try MiddlePolicyChecks.mu(xml) == (script ? [] : [4]))
                let plus = try #require(xml.nodes(forXPath: "//*[local-name()='mo'][text()='+']").first as? XMLElement)
                #expect(plus.sm02Attribute(forName: "form")?.stringValue == "infix")
                #expect(MiddlePolicyChecks.nextMu(plus, offset: -1) == (!script && before ? 4 : nil))
                #expect(MiddlePolicyChecks.nextMu(plus, offset: 1) == (!script && !before ? 4 : nil))
            }
        }
    }
}

@Test func classlessMiddleRealRelationsScopesNullAndOverridesStayDistinct() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters(), exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let cases: [(String, [Int])] = [
        (#"\left(a\mid b\right)"#, [5,5]), (#"\left\{x\middle|x>0\right\}"#, [5,5]),
        (#"x\left(a\middle|b\right)y"#, [3,3]), (#"\left(a{\middle|}+b\right)"#, [4,4]),
        (#"\left(a\mathrm{\middle|}+b\right)"#, [4]), (#"\left(a\middle.b\right)"#, []),
        (#"\left(a\boldsymbol{\middle|}b\right)"#, [5,5]), (#"\left(a\,\middle|\,b\right)"#, [3,3]),
        (#"\left(a\middle|\left[b\middle|c\right]\right)"#, [])]
    for (source, expected) in cases {
        for mode in [MathMode.inline, .display] {
            let doc = try MiddlePolicyChecks.compile(source, registry, mode)
            let bundle = try MiddlePolicyChecks.export(doc, exporter), xml = try XMLDocument(xmlString: bundle.markup)
            #expect(try MiddlePolicyChecks.mu(xml) == expected, "\(source)")
            #expect(bundle.notation == doc && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
            for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
            if source.contains(#"\middle."#) {
                #expect(try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-null-policy='texNullSpace'][@width='0.12em']").count == 1)
            }
            if source.contains(#"{\middle|}"#) && !source.contains("boldsymbol") && !source.contains("mathrm") {
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo'][@data-delimiter-side='middle'][@minsize='1.2em'][@maxsize='1.2em']").count == 1)
                #expect(try xml.nodes(forXPath: "//*[@data-group='true']").count > 0)
            }
            if source.contains("boldsymbol") {
                #expect(try xml.nodes(forXPath: "//*[@data-atom-class-override='relation']").count == 1)
            }
        }
    }
}

@Test func classlessMiddleOtherRegistryPoliciesDoNotActivateOrChangeDefaults() throws {
    let registries = try [RegistrySnapshot.firstSlice(), .selected(), .ordinaryASCII(), .greek123(), .symbolsAll(),
                          .fontsF2Dotless(), .operatorsAndFunctions(), OperatorCoverage.candidate()]
    for registry in registries {
        let doc = try MiddlePolicyChecks.compile("x", registry)
        let normal = CoreExporter(registry: registry), explicit = CoreExporter(registry: registry, middleSpacing: .legacyRelations)
        #expect(try MiddlePolicyChecks.export(doc, normal) == MiddlePolicyChecks.export(doc, explicit))
        let wrong = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        #expect(wrong.producerRevision == normal.producerRevision)
        guard case .unsupported(let errors) = try wrong.export(doc, target: .candidate2025) else {
            Issue.record("Unadmitted classless registry enabled"); continue
        }
        #expect(errors.map(\.code) == [.resourceMismatch] && errors.allSatisfy { $0.backend == .core })
    }
    #expect(try CoreExporter().middleSpacing == .legacyRelations)
}

@Test func classlessMiddleXmlOriginsAndSemanticFactsArePreserved() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters(), exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let source = #"\left(a{\scriptstyle b\middle|c}\middle|\left[d\middle|e\right]\right)"#
    let doc = try MiddlePolicyChecks.compile(source, registry), bundle = try MiddlePolicyChecks.export(doc, exporter)
    #expect(bundle.notation == doc && doc.schemaVersion == 5 && doc.draft.producer == .compatibilityCompiler(revision: "W10.B.TeX.opdelim.v1"))
    let xml = try XMLDocument(xmlString: bundle.markup)
    #expect(xml.rootElement()?.uri == "http://www.w3.org/1998/Math/MathML")
    #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == source)
    for node in doc.draft.nodes {
        let element = try #require(xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").first as? XMLElement)
        let bytes = Data(try #require(element.sm02Attribute(forName: "data-origin")?.stringValue).utf8)
        #expect(try JSONDecoder().decode(NotationOrigin.self, from: bytes) == node.origin)
        if node.delimiterIntent?.side == .middle {
            #expect(node.delimiterIntent?.atomClass == .relation)
            #expect(element.sm02Attribute(forName: "data-atom-class")?.stringValue == "relation")
            #expect(element.sm02Attribute(forName: "lspace")?.stringValue == "0em" && element.sm02Attribute(forName: "rspace")?.stringValue == "0em")
        }
    }
}

@Test func classlessMiddleXmlBudgetsAndFailureStateRemainBounded() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters(), exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let source = #"\left(a\middle|b\right)"#
    let clean = try MiddlePolicyChecks.compile(source, registry), baseline = try MiddlePolicyChecks.export(clean, exporter)
    let small = try MiddlePolicyChecks.compile(source, registry, budgets: .init(drawOperations: 3))
    guard case .failed(let budget) = try exporter.export(small, target: .candidate2025) else {
        Issue.record("Classless element budget bypassed"); return
    }
    #expect(budget.map(\.code) == [.resourceExhausted])
    let symbol = try #require(registry.manifest.symbols.first { $0.text == "x" && $0.role == .identifier })
    // Keep the admitted atom tuple. Oversized unregistered text correctly fails
    // membership first, so exercise the byte writer through escaped provenance.
    let controls: [(String, String?, Diagnostic.Code)] = [("\u{0000}", nil, .unsupportedFeature),
        ("x", String(repeating: "&", count: CoreExporter.maximumMarkupBytes / 5 + 1), .resourceExhausted)]
    for (sourceText, recipeID, expected) in controls {
        let primary = try SourceDocument(key: .init(documentID: "B11.manual.CoreNegative", revision: 1), text: sourceText, profile: .katex019)
        let manual = try ValidatedNotationDocument(.init(sources: .init(primary: primary), registry: registry.identity, mode: .inline,
            producer: .manualContractFixture(id: "B11.backend-only"), root: .init(rawValue: 0),
            nodes: [.init(id: .init(rawValue: 0), kind: .atom(text: symbol.text, role: symbol.role, atomClass: symbol.atomClass, variant: symbol.variant),
                origin: .init(spans: [primary.span(0..<1)], recipeID: recipeID), compatibilityFace: symbol.compatibilityFace,
                coreText: symbol.coreText)], atomContractRevision: OperatorDelimiterContract.revision))
        let outcome = try exporter.export(manual, target: .candidate2025)
        switch outcome {
        case .unsupported(let errors): #expect(expected == .unsupportedFeature && errors.map(\.code) == [expected])
        case .failed(let errors): #expect(expected == .resourceExhausted && errors.map(\.code) == [expected])
        default: Issue.record("Core negative returned partial/success")
        }
        #expect(try MiddlePolicyChecks.export(clean, exporter) == baseline)
    }
}
