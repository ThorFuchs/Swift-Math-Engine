import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

/// User macros export through the one grammar like the formula they expand to.
final class MacroPresentationTests: XCTestCase {
    func testMacrosExportPresentationThroughTheOneGrammar() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for (index, text) in [#"\sum_{i=1}^{n}i"#, #"\left(x+y\right)"#, #"\begin{matrix}a&b\\c&d\end{matrix}"#, #"\hat{x}"#,
                              "\\def\\f#1{#1+#1}\\f{x}"].enumerated() {
            let source = SourceDocument(key: .init(documentID: "macro-presentation-\(index)", revision: 1), text: text, profile: W24Contract.sourceProfile)
            let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
            guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(compile) else {
                XCTFail("Source rejected \(text)"); continue
            }
            guard case .exported(let output) = try exporter.export(document, target: .presentationW23) else {
                XCTFail("Presentation rejected \(text)"); continue
            }
            XCTAssertTrue(output.markup.contains("<math"), text)
            if text.hasPrefix("\\def") {
                XCTAssertEqual(output.markup.components(separatedBy: ">x</mi>").count - 1, 2)
                XCTAssertTrue(output.markup.contains(">+</mo>"))
            }
        }
    }
}
