// B-owned actual G4 source/Core controls; no native or reference assertions.
// Execution belongs to the scheduled supported-host lane.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchAuthoring {
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B13.G4.control", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let result = try MathEngine(compiler: TeXCompiler(registry: registry))
            .compile(request(text, registry: registry, mode: mode, budgets: budgets))
        guard case .completed(.compiled(let doc)) = result else {
            throw ContractError.invalid("Actual G4 source rejected: " + text + "; " + String(describing: result))
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W14.B.TeX.authoring.v2"))
        #expect(doc.schemaVersion == 7 && doc.draft.atomContractRevision == AuthoringContract.revision)
        #expect(doc.draft.registry == registry.identity && doc.draft.sources.definitions.isEmpty)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle)).export(doc)
    }
    static func text(_ origin: NotationOrigin, doc: ValidatedNotationDocument) throws -> String {
        let span = try #require(origin.spans.first)
        #expect(origin.spans.count == 1 && span.source == doc.draft.sources.primary.key)
        return String(decoding: Array(doc.draft.sources.primary.text.utf8)[span.start..<span.end], as: UTF8.self)
    }
}


private extension StretchAuthoring {
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static func environment(_ env: TableEnvironment, _ body: String, preamble: String? = nil) -> String {
        let argument = env.isArray ? "{" + (preamble ?? "c") + "}" : env == .subarray ? "{c}"
            : env == .alignedat ? "{1}" : env.isStarred ? "[r]" : ""
        return #"\begin{"# + env.rawValue + "}" + argument + body + #"\end{"# + env.rawValue + "}"
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> (NotationNode, [[NodeID]], TableIntent) {
        for node in doc.draft.nodes {
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
        }
        throw ContractError.invalid("No actual shared G4 table")
    }
    static func unsupported(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws {
        guard case .unsupported(let errors) = try core(doc, registry: registry) else {
            Issue.record("Authored signed/decorated intent acquired an unreviewed Core bundle"); return
        }
        #expect(errors.map(\.code) == [.unsupportedFeature])
        #expect(errors.allSatisfy { $0.backend == .core && !$0.spans.isEmpty })
    }
    static func exported(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try core(doc, registry: registry) else {
            throw ContractError.invalid("Reviewed logical G4 Core recipe did not export")
        }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W14.B.Core.authoring.v2")
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        return bundle
    }
    static func rejected(_ text: String, code: Diagnostic.Code, registry: RegistrySnapshot,
                         budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry)
            .compile(request(text, registry: registry, budgets: budgets)) else {
            Issue.record("Expected bounded G4 source rejection: \(text)"); return
        }
        #expect(errors.map(\.code) == [code])
        #expect(errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
    }
}








