import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathContractFixtures
import SwiftMathTeX
import SwiftMathMathML

private func bundle(_ notation: ValidatedNotationDocument) throws -> CoreExportBundle {
    guard case .exported(let bundle) = try CoreExporter(registry: .firstSlice()).export(notation, target: .candidate2025) else {
        throw ContractError.invalid("Expected direct Core export")
    }
    return bundle
}
private func count(_ name: String, in xml: XMLDocument) throws -> Int {
    try xml.nodes(forXPath: "//*[local-name()='" + name + "']").count
}
private func changing(_ fixed: ValidatedNotationDocument, mode: MathMode? = nil,
                      nodes: [NotationNode]? = nil, source: SourceDocument? = nil,
                      budgets: EngineBudgets? = nil) throws -> ValidatedNotationDocument {
    try .init(.init(sources: source.map { .init(primary: $0) } ?? fixed.draft.sources,
        registry: fixed.draft.registry, mode: mode ?? fixed.draft.mode,
        producer: fixed.draft.producer, root: fixed.draft.root, nodes: nodes ?? fixed.draft.nodes), budgets: budgets ?? fixed.budgets)
}

@Test func independentFixedNotationExportsOnlyDirectCoreWithExplicitDependencies() throws {
    for id in ["g00-f03", "g00-f05"] {
        let fixed = try ContractFixtures.notation(fixtureID: id)
        let output = try bundle(fixed)
        #expect(output.notation.draft.producer == fixed.draft.producer)
        #expect(output.coreSnapshot == .candidate2025)
        #expect(output.css.isEmpty && output.resourceDependencies.isEmpty)
        #expect(output.stylesheetRevision == CoreExporter.revision)
        #expect(output.diagnostics.allSatisfy { $0.severity == .note })
        let xml = try XMLDocument(xmlString: output.markup)
        #expect(xml.rootElement()?.uri == "http://www.w3.org/1998/Math/MathML")
        let source = try #require(xml.nodes(forXPath: "//*[local-name()='annotation']").first)
        #expect(source.stringValue?.utf8.elementsEqual(fixed.draft.sources.primary.text.utf8) == true)
        let linked = try xml.nodes(forXPath: "//*[@data-node]")
        #expect(linked.count == fixed.draft.nodes.count)
        for case let element as XMLElement in linked {
            let idText = try #require(element.sm02Attribute(forName: "data-node")?.stringValue)
            let id = try #require(UInt32(idText))
            let originText = try #require(element.sm02Attribute(forName: "data-origin")?.stringValue)
            let origin = try JSONDecoder().decode(NotationOrigin.self, from: Data(originText.utf8))
            #expect(origin == fixed.draft.nodes.first { $0.id.rawValue == id }?.origin)
        }
        let allowed: Set<String> = ["math", "semantics", "annotation", "mi", "mn", "mo", "mrow", "mfrac", "msqrt", "mroot",
                                    "msub", "msup", "msubsup", "munder", "mover", "munderover", "mtext"]
        for element in try xml.nodes(forXPath: "//*") { #expect(allowed.contains(element.localName ?? "")) }
        if id == "g00-f03" {
            #expect(try count("mfrac", in: xml) == 1)
            #expect(try count("msqrt", in: xml) == 1)
            #expect(try count("msup", in: xml) == 1)
        } else { #expect(try count("munderover", in: xml) == 1) }
    }
}

@Test func realSourceUsesTheSameIndependentCoreBackend() throws {
    let compiler = try TeXCompiler(registry: .firstSlice())
    for id in ["g00-f03", "g00-f05"] {
        let fixed = try ContractFixtures.notation(fixtureID: id)
        let request = try CompileRequest(sources: fixed.draft.sources, registry: fixed.draft.registry, mode: fixed.draft.mode)
        guard case .compiled(let real) = try compiler.compile(request) else { Issue.record("Actual source rejected"); continue }
        let output = try bundle(real)
        #expect(output.notation.draft.producer == .compatibilityCompiler(revision: TeXCompiler.revision))
        let actualXML = try XMLDocument(xmlString: output.markup)
        let fixedXML = try XMLDocument(xmlString: bundle(fixed).markup)
        for name in ["mrow", "mfrac", "msqrt", "msup", "msub", "munderover", "mi", "mn", "mo"] {
            #expect(try count(name, in: actualXML) == count(name, in: fixedXML))
        }
    }
}

@Test func sumPlacementTracksEffectiveStyleIncludingFractionAndScriptChildren() throws {
    let sum = try ContractFixtures.notation(fixtureID: "g00-f05")
    let inline = try XMLDocument(xmlString: bundle(changing(sum, mode: .inline)).markup)
    #expect(try count("msubsup", in: inline) == 1)
    #expect(try count("munderover", in: inline) == 0)
    var nodes = sum.draft.nodes
    let source = sum.draft.sources.primary
    let origin = try NotationOrigin(spans: [source.span(0..<17)])
    let denominator = NodeID(rawValue: 13)
    let root = NodeID(rawValue: 14)
    nodes.append(.init(id: denominator, kind: .atom(text: "2", role: .number, atomClass: .ordinary, variant: .normal), origin: origin))
    nodes.append(.init(id: root, kind: .fraction(numerator: sum.draft.root, denominator: denominator, style: .inherited, bar: true), origin: origin))
    let nested = try ValidatedNotationDocument(.init(sources: sum.draft.sources, registry: sum.draft.registry, mode: .display,
        producer: sum.draft.producer, root: root, nodes: nodes))
    let fraction = try XMLDocument(xmlString: bundle(nested).markup)
    #expect(try count("munderover", in: fraction) == 0) // Numerator is text style, despite display root.
    #expect(try count("msubsup", in: fraction) == 1)
    nodes[nodes.count - 1] = .init(id: root, kind: .scripts(base: denominator, lower: nil, upper: sum.draft.root, placement: .side), origin: origin)
    let scripted = try ValidatedNotationDocument(.init(sources: sum.draft.sources, registry: sum.draft.registry, mode: .display,
        producer: sum.draft.producer, root: root, nodes: nodes))
    #expect(try count("munderover", in: XMLDocument(xmlString: bundle(scripted).markup)) == 0)
}

@Test func sourceAndTextLabelsEscapeCentrallyWithoutExecutableMarkup() throws {
    let fixed = try ContractFixtures.notation(fixtureID: "g00-f03")
    let payload = "<&\"'\t\r\n<script onload=\"x\">😀</script>"
    var nodes = fixed.draft.nodes
    let old = nodes[3]
    nodes[3] = .init(id: old.id, kind: .atom(text: payload, role: .text, atomClass: .ordinary, variant: .normal),
        origin: .init(spans: old.origin.spans, recipeID: payload))
    let source = SourceDocument(key: fixed.draft.sources.primary.key, text: fixed.draft.sources.primary.text + payload, profile: .katex019)
    let output = try bundle(changing(fixed, nodes: nodes, source: source))
    let xml = try XMLDocument(xmlString: output.markup)
    #expect(try count("script", in: xml) == 0)
    #expect(try xml.nodes(forXPath: "//*[local-name()='mtext']").first?.stringValue?.utf8.elementsEqual(payload.utf8) == true)
    #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue?.utf8.elementsEqual(source.text.utf8) == true)
    let textElement = try #require(xml.nodes(forXPath: "//*[local-name()='mtext']").first as? XMLElement)
    let json = try #require(textElement.sm02Attribute(forName: "data-origin")?.stringValue)
    #expect(try JSONDecoder().decode(NotationOrigin.self, from: Data(json.utf8)).recipeID?.utf8.elementsEqual(payload.utf8) == true)
}

@Test func unsupportedStylesInvalidXMLAndElementExhaustionReturnExplicitOutcomes() throws {
    let fixed = try ContractFixtures.notation(fixtureID: "g00-f03")
    var nodes = fixed.draft.nodes
    let old = nodes[3]
    nodes[3] = .init(id: old.id, kind: .atom(text: "1", role: .number, atomClass: .ordinary, variant: .bold), origin: old.origin)
    guard case .unsupported(let styleErrors) = try CoreExporter(registry: .firstSlice()).export(changing(fixed, nodes: nodes), target: .candidate2025) else {
        Issue.record("Bold variant silently exported"); return
    }
    #expect(styleErrors.first?.code == .unsupportedFeature)
    #expect(styleErrors.first?.spans == old.origin.spans)
    let badSource = SourceDocument(key: fixed.draft.sources.primary.key, text: fixed.draft.sources.primary.text + "\u{0}", profile: .katex019)
    guard case .unsupported(let xmlErrors) = try CoreExporter(registry: .firstSlice()).export(changing(fixed, source: badSource), target: .candidate2025) else {
        Issue.record("Invalid XML scalar exported"); return
    }
    #expect(xmlErrors.first?.code == .unsupportedFeature)
    guard case .failed(let budgetErrors) = try CoreExporter(registry: .firstSlice()).export(changing(fixed, budgets: .init(drawOperations: 3)), target: .candidate2025) else {
        Issue.record("Core element budget ignored"); return
    }
    #expect(budgetErrors.first?.code == .resourceExhausted)
}

@Test func forcedFractionStyleAndBarIntentAreExplicitCoreAttributes() throws {
    let fixed = try ContractFixtures.notation(fixtureID: "g00-f03")
    for (style, value) in [(FractionStyle.display, "true"), (.text, "false")] {
        var nodes = fixed.draft.nodes
        let old = nodes[0]
        guard case .fraction(let n, let d, _, _) = old.kind else { return }
        nodes[0] = .init(id: old.id, kind: .fraction(numerator: n, denominator: d, style: style, bar: false), origin: old.origin)
        let xml = try XMLDocument(xmlString: bundle(changing(fixed, nodes: nodes)).markup)
        let element = try #require(xml.nodes(forXPath: "//*[local-name()='mfrac']").first as? XMLElement)
        #expect(element.sm02Attribute(forName: "displaystyle")?.stringValue == value)
        #expect(element.sm02Attribute(forName: "scriptlevel")?.stringValue == "0")
        #expect(element.sm02Attribute(forName: "linethickness")?.stringValue == "0")
    }
}

@Test func indexedRootAndSingleOperatorAttachmentsUseCoreChildOrder() throws {
    for (source, expected) in [("\\sqrt[2]{x}", "mroot"), ("\\sqrt[]{x}", "mroot"), ("\\sum_1", "munder"), ("\\sum^2", "mover")] {
        let input = SourceDocument(key: .init(documentID: "core-extra", revision: 1), text: source, profile: .katex019)
        let request = try CompileRequest(sources: .init(primary: input), registry: RegistrySnapshot.firstSliceIdentity, mode: .display)
        guard case .compiled(let real) = try TeXCompiler(registry: .firstSlice()).compile(request) else { Issue.record("Source rejected"); continue }
        let xml = try XMLDocument(xmlString: bundle(real).markup)
        #expect(try count(expected, in: xml) == 1)
        if expected == "munder" || expected == "mover" {
            let element = try #require(xml.nodes(forXPath: "//*[local-name()='" + expected + "']").first as? XMLElement)
            #expect(element.sm02Attribute(forName: expected == "munder" ? "accentunder" : "accent")?.stringValue == "false")
            #expect(element.sm02Attribute(forName: expected == "munder" ? "accent" : "accentunder") == nil)
        }
        if expected == "mroot" {
            let element = try #require(xml.nodes(forXPath: "//*[local-name()='mroot']").first as? XMLElement)
            #expect(element.child(at: 0)?.stringValue == "x")
            #expect(element.child(at: 1)?.stringValue == (source.contains("[]") ? "" : "2"))
        }
    }
    let sum = try ContractFixtures.notation(fixtureID: "g00-f05")
    for (placement, mode, expected) in [(AttachmentPlacement.side, MathMode.display, "msubsup"), (.limits, .inline, "munderover")] {
        var nodes = sum.draft.nodes
        let old = nodes[1]
        guard case .scripts(let base, let lower, let upper, _) = old.kind else { return }
        nodes[1] = .init(id: old.id, kind: .scripts(base: base, lower: lower, upper: upper, placement: placement), origin: old.origin)
        #expect(try count(expected, in: XMLDocument(xmlString: bundle(changing(sum, mode: mode, nodes: nodes)).markup)) == 1)
    }
}

@Test func escapedCoreByteCeilingRejectsWithoutPublishingPartialOutput() throws {
    // A manual backend stress control, not source parsing or a catalogue edit.
    // Ampersands expand to five XML bytes each; a valid Model atom can exceed
    // the exporter's independent byte ceiling even with a tiny source archive.
    let fixed = try ContractFixtures.notation(fixtureID: "g00-f03")
    var nodes = fixed.draft.nodes
    let old = nodes[3]
    let text = String(repeating: "&", count: CoreExporter.maximumMarkupBytes / 5 + 1)
    nodes[3] = .init(id: old.id, kind: .atom(text: text, role: .text, atomClass: .ordinary, variant: .normal), origin: old.origin)
    guard case .failed(let diagnostics) = try CoreExporter(registry: .firstSlice()).export(changing(fixed, nodes: nodes), target: .candidate2025) else {
        Issue.record("Oversized escaped markup published"); return
    }
    #expect(diagnostics.first?.code == .resourceExhausted)
    #expect(diagnostics.first?.component == .mathML)
    #expect(diagnostics.first?.spans == old.origin.spans)
}
