import Foundation
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
}
let first = try RegistrySnapshot.firstSlice()
let engine = StructuralEngine(registry: first)
for mode in [MathMode.inline, .display] {
    let text = "% 😀\nx^2+\\frac{1}{\\sqrt{x}}"
    let source = SourceDocument(key: .init(documentID: "client-utf8", revision: 1), text: text, profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: first.identity, mode: mode)
    guard case .compiled(let notation) = try engine.compile(request) else { fatalError("source rejected") }
    require(notation.draft.sources.primary.text.utf8.elementsEqual(text.utf8), "UTF-8 changed")
    require(notation.draft.mode == mode, "mode changed")
    guard case .exported(let core) = try engine.export(notation, target: .candidate2025) else { fatalError("Core rejected") }
    require(core.markup.contains("<mfrac") && core.markup.contains("<msqrt"), "structure missing")
    print("SM02_CLIENT ordinary=compiled mode=\(mode.rawValue) core=exported utf8=exact")
}
let bad = SourceDocument(key: .init(documentID: "bad", revision: 1), text: "\\frac{", profile: .katex019)
let badRequest = try CompileRequest(sources: .init(primary: bad), registry: first.identity, mode: .inline)
guard case .rejected(let diagnostics) = try engine.compile(badRequest), !diagnostics.isEmpty else { fatalError("malformed accepted") }
let good = SourceDocument(key: .init(documentID: "recovery", revision: 2), text: "x+1", profile: .katex019)
let goodRequest = try CompileRequest(sources: .init(primary: good), registry: first.identity, mode: .inline)
guard case .compiled = try engine.compile(goodRequest) else { fatalError("same engine recovery failed") }
print("SM02_CLIENT malformed=rejected same-engine=recovered")
let registry = try RegistrySnapshot.w24EverydaySource()
let macroEngine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
func request(_ text: String) throws -> CompileRequest {
    try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "macro", revision: 1), text: text, profile: W24Contract.sourceProfile)), registry: registry.identity, mode: .inline)
}
let macroRequest = try MacroCompileRequest(compile: request(#"\def\f#1{#1+#1}\f{x}"#), selection: .symbolsV1)
guard case .compiled(let macro) = try macroEngine.compileMacro(macroRequest) else { fatalError("macro rejected") }
guard case .exported(let presentation) = try macroEngine.exportMacro(macro) else { fatalError("presentation rejected") }
require(presentation.markup.contains(">x</mi>"), "presentation text missing")
guard case .unsupported = try macroEngine.exportMacro(macro, target: .candidate2025) else { fatalError("macro Core accepted") }
do {
    _ = try ValidatedNotationDocument(macro.inspection.draft)
    fatalError("decoded macro inspection gained authority")
} catch {
    // The public validator must not turn unauthenticated inspection into authority.
}
let scoped = try MacroCompileRequest(compile: request(#"\newcommand{\f}{x}{\renewcommand{\f}{y}\f}\f"#), selection: .definitionsV1)
guard case .compiled(let scopedResult) = try macroEngine.compileMacro(scoped) else { fatalError("scoped macro rejected") }
let atoms = scopedResult.inspection.draft.nodes.compactMap { node -> String? in if case .atom(let text, _, _, _) = node.kind { return text }; return nil }
require(atoms == ["y", "x"], "macro scope changed")
let relationRequest = try request(#"\neq x"#)
guard case .compiled(let relation) = try macroEngine.compile(relationRequest),
      let node = relation.draft.nodes.first(where: { $0.negatedRelationIntent != nil }),
      let span = node.origin.spans.first else { fatalError("generated relation missing") }
let relationText = try relationRequest.sources.primary.slice(span)
require(relationText == #"\neq"#, "relation provenance changed")
print("SM02_CLIENT scoped=verified generated-relation=verified presentation=exported core-macro=refused unauthenticated=refused")
