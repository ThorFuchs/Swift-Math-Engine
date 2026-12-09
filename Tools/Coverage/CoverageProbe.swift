import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

struct Input: Decodable { let source: String; let display: Bool }
struct Output: Encodable { let source: String; let display: Bool; let compiled: [String]; let exported: [String] }
let inputs = try JSONDecoder().decode([Input].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let registry = try RegistrySnapshot.w24EverydaySource()
let compiler = TeXCompiler(registry: registry)
let structural = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
let textExporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .textStylesV2)
let macros: [MacroSelection] = [.symbolsV1, .symbolsAndScriptsV1, .structuresV1, .structuresV2, .definitionsV1, .definitionsV2, .builtinsV1,
    .sharedV1, .sharedV2, .sharedV3, .sharedV4, .sharedV5, .sharedV6, .sharedV7, .sharedV8, .sharedV9, .sharedV10, .sharedV11, .sharedV12, .sharedV13, .sharedV14, .sharedV15]
let texts: [TextSelection] = [.inlineTextV1, .inlineTextV2, .inlineTextV3, .inlineTextV4]
func request(_ i: Input, _ n: Int, _ profile: SourceProfile) throws -> CompileRequest {
    let source = SourceDocument(key: .init(documentID: "cov\(n)", revision: 0), text: i.source, profile: profile)
    return try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: i.display ? .display : .inline, budgets: .init())
}
var outputs: [Output] = []
for (n, input) in inputs.enumerated() {
    var compiled: [String] = [], exported: [String] = []
    if let r = try? request(input, n, .katex0191) {
        if case .compiled(let doc)? = try? compiler.compile(r) {
            compiled.append("math")
            if case .exported? = try? structural.export(doc, target: .presentationW23) { exported.append("math") }
        }
        for m in macros {
            guard let mr = try? MacroCompileRequest(compile: r, selection: m), case .compiled(let c)? = try? compiler.compileMacro(mr) else { continue }
            compiled.append(m.rawValue)
            if case .exported? = try? structural.exportMacro(c) { exported.append(m.rawValue) }
        }
    }
    if !input.display {
        for t in texts {
            guard let r = try? request(input, n, t.sourceProfile), let tr = try? TextCompileRequest(compile: r, selection: t),
                  case .compiled(let c)? = try? compiler.compileText(tr) else { continue }
            compiled.append(t.rawValue)
            if case .exported? = try? textExporter.exportText(c, target: .presentationW23) { exported.append(t.rawValue) }
        }
    }
    outputs.append(.init(source: input.source, display: input.display, compiled: compiled, exported: exported))
    if n % 1000 == 0 { FileHandle.standardError.write("\(n)\n".data(using: .utf8)!) }
}
try JSONEncoder().encode(outputs).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
