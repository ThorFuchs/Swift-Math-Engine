import Foundation
import SwiftMathBootstrap
import SwiftMathEngine
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathTeX

let tests = Set(CommandLine.arguments.dropFirst())
func selected(_ name: String) -> Bool { tests.isEmpty || tests.contains(name) }
if selected("sha") {
    let expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    guard try FixtureIntegrity.matches(bytes: Array("abc".utf8), expectedSHA256Hex: expected),
          try !FixtureIntegrity.matches(bytes: Array("abd".utf8), expectedSHA256Hex: expected) else { fatalError("SHA-256 control failed") }
    print("SHA-256 passed")
}
if selected("resource") {
    guard let url = Bundle.module.url(forResource: "sentinel", withExtension: "txt"),
          try String(contentsOf: url, encoding: .utf8) == "swift-math-wasi-resource\n" else { fatalError("Resource control failed") }
    print("resource passed")
}
if selected("source") {
    let source = SourceDocument(key: .init(documentID: "wasm", revision: 1), text: "x+1", profile: W24Contract.sourceProfile)
    guard source.text == "x+1" else { fatalError("Source control failed") }
    print("source passed")
}
if selected("registry") {
    _ = try RegistrySnapshot.w24EverydaySource()
    print("registry passed")
}
if selected("request") || selected("compiler") || selected("plain") {
    let registry = try RegistrySnapshot.w24EverydaySource()
    let source = SourceDocument(key: .init(documentID: "wasm", revision: 1), text: "x+1", profile: W24Contract.sourceProfile)
    let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
    if selected("request") { print("request passed") }
    if selected("compiler") || selected("plain") {
        let compiler = TeXCompiler(registry: registry)
        if selected("compiler") { print("compiler creation passed") }
        if selected("plain") {
            guard case .compiled = try compiler.compile(request) else { fatalError("plain compile rejected") }
            print("plain compile passed")
        }
    }
}
let engine = MathEngine()
if selected("compile") {
    _ = try engine.compile("x+1")
    print("compilation passed")
}
if selected("macro") || selected("mathml") {
    let compiled = try engine.compile(#"\def\f#1{\frac{#1}{2}}\f{x}"#)
    if selected("macro") { print("macro expansion passed") }
    if selected("mathml") {
        let output = try engine.presentationMathML(compiled)
        guard output.markup.contains("<mfrac") else { fatalError("MathML control failed") }
        print("Presentation MathML passed")
    }
}
