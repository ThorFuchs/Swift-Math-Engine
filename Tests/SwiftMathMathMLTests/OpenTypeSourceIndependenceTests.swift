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








