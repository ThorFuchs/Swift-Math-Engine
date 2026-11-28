import Foundation
import CryptoKit
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathTeX
import RhoeMathMathML

func record<T: Encodable>(_ id: String, _ value: T) throws {
    let bytes = try InspectionEncoding.encode(value)
    let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    guard let root = ProcessInfo.processInfo.environment["SM02_SEMANTIC_OUTPUT"] else { fatalError("Missing owned semantic output root") }
    try FileManager.default.createDirectory(at: URL(fileURLWithPath: root, isDirectory: true), withIntermediateDirectories: true)
    try bytes.write(to: URL(fileURLWithPath: root, isDirectory: true).appendingPathComponent(id + ".json"), options: .withoutOverwriting)
    print("SM02_SEMANTIC id=\(id) bytes=\(bytes.count) sha256=\(hash)")
}
let first = try RegistrySnapshot.firstSlice()
let compiler = TeXCompiler(registry: first)
let exporter = CoreExporter(registry: first)
for (id, text, mode) in [("ordinary-inline", "x+1", MathMode.inline), ("ordinary-display", "x+1", .display), ("fraction-radical-scripts", #"x^2+\frac{1}{\sqrt{x}}"#, .display), ("malformed", #"\frac{"#, .inline)] {
    let source = SourceDocument(key: .init(documentID: id, revision: 1), text: text, profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: first.identity, mode: mode)
    let outcome = try compiler.compile(request)
    try record(id + ".compile", outcome)
    if case .compiled(let document) = outcome { try record(id + ".core", exporter.export(document, target: .candidate2025)) }
}
let registry = try RegistrySnapshot.w24EverydaySource()
let w24 = TeXCompiler(registry: registry)
let presentation = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
func request(_ text: String, _ id: String) throws -> CompileRequest {
    try CompileRequest(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: text, profile: W24Contract.sourceProfile)), registry: registry.identity, mode: .inline)
}
try record("relation.compile", w24.compile(request(#"\neq x"#, "relation")))
for (id, text, selection) in [("macro", #"\def\f#1{#1+#1}\f{x}"#, MacroSelection.symbolsV1), ("scoped", #"\newcommand{\f}{x}{\renewcommand{\f}{y}\f}\f"#, .definitionsV1)] {
    let input = try MacroCompileRequest(compile: request(text,id), selection: selection)
    guard case .compiled(let result) = try w24.compileMacro(input) else { fatalError("Donor macro rejected: " + id) }
    try record(id + ".inspection", result.inspection)
    try record(id + ".presentation", presentation.exportMacro(result))
    try record(id + ".core-refusal", presentation.exportMacro(result, target: .candidate2025))
}
