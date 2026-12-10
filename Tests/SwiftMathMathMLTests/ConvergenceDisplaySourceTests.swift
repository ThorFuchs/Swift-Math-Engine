import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum Equation19 {
    static func source(_ body: String) -> String { #"\begin{equation*}"# + body + #"\end{equation*}"# }
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B18.equation19", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry: registry, mode: mode))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("W19 equation source " + text + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return doc
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> (NotationNode, [[NodeID]], TableIntent) {
        let node = try #require(doc.draft.nodes.first { if case .table(_, let intent) = $0.kind { intent.environment == .equationStar } else { false } })
        guard case .table(let rows, let intent) = node.kind else { throw ContractError.invalid("Missing equation table") }
        #expect(rows.count == 1 && rows[0].count == 1 && intent.authoring == nil)
        return (node, rows, intent)
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .convergenceW19)
    }
    static func inspect(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> TableIntent {
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W19.B.TeX.features-display.v1"))
        let (_, _, intent) = try table(doc), archive = doc.draft.sources.primary
        var last = try #require(intent.displayProvenance?.beginName.end)
        for record in intent.ignoredDisplayBreaks {
            #expect(try archive.slice(record.command) == #"\\"# && record.command.start >= last)
            last = record.command.end
            if let origin = record.sizeOrigin {
                let span = try #require(origin.spans.first), literal = try archive.slice(span)
                #expect(origin.spans.count == 1 && literal.first == "[" && literal.last == "]" && record.size != nil)
                #expect(span.start >= last); last = span.end
            } else { #expect(record.size == nil) }
        }
        let saved = try InspectionEncoding.encode(doc), before = try core(doc, registry: registry)
        guard case .exported(let bundle) = before else { throw ContractError.invalid("W19 equation Core: " + String(decoding: try InspectionEncoding.encode(before), as: UTF8.self)) }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W19.B.Core.convergence.v1")
        #expect(!bundle.diagnostics.contains { $0.featureID == FeatureContract.ignoredDisplayBreakPolicy })
        #expect(try core(doc, registry: registry) == before)
        #expect(try InspectionEncoding.encode(doc) == saved)
        return intent
    }
    static func reject(_ text: String, registry: RegistrySnapshot, code: Diagnostic.Code,
                       mode: MathMode = .display, budgets: EngineBudgets = .init()) throws {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry: registry, mode: mode, budgets: budgets))
        let actual = String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)
        guard case .rejected(let errors) = outcome else { throw ContractError.invalid("Expected equation rejection: " + text + "; actual=" + actual) }
        #expect(errors.first?.code == code && errors.first?.backend == .source && errors.first?.spans.isEmpty == false,
                "source=\(text); expectedCode=\(code); actual=\(actual)")
    }
}




