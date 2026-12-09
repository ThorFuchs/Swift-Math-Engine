import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

final class MacroPresentationTests: XCTestCase {
    func testSharedV2StructuralCasesUseLiveCompilationForPresentation() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for (index, text) in [#"\sum_{i=1}^{n}i"#, #"\left(x+y\right)"#, #"\begin{matrix}a&b\\c&d\end{matrix}"#, #"\hat{x}"#].enumerated() {
            let source = SourceDocument(key: .init(documentID: "shared-v2-\(index)", revision: 1), text: text, profile: W24Contract.sourceProfile)
            let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
            let request = try MacroCompileRequest(compile: compile, selection: .sharedV2)
            guard case .compiled(let result) = try TeXCompiler(registry: registry).compileMacro(request) else {
                XCTFail("Shared v2 source rejected \(text)"); continue
            }
            XCTAssertEqual(result.notation.schemaVersion, MacroCompilationContract.sharedV2NotationSchemaVersion)
            guard case .exported(let output) = try exporter.exportMacro(result) else {
                XCTFail("Shared v2 Presentation rejected \(text)"); continue
            }
            XCTAssertEqual(output.stylesheetRevision, "RC1.S2.presentation.macro.shared.v2")
            XCTAssertTrue(output.markup.contains("<math"))
        }
    }

    func testLiveMacroExportsPresentationAndOldRouteRejects() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let source = SourceDocument(key: .init(documentID: "macro-mathml", revision: 1), text: "\\def\\f#1{#1+#1}\\f{x}", profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
        let request = try MacroCompileRequest(compile: compile, selection: .symbolsV1)
        guard case .compiled(let result) = try TeXCompiler(registry: registry).compileMacro(request) else { return XCTFail("Macro source rejected") }
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .exported(let bundle) = try exporter.exportMacro(result) else { return XCTFail("Macro presentation failed") }
        XCTAssertEqual(bundle.coreSnapshot, .presentationW23)
        XCTAssertEqual(bundle.stylesheetRevision, "RC1.S2.presentation.macro.symbols.v1")
        XCTAssertTrue(bundle.markup.contains(">x</mi>"))
        XCTAssertTrue(bundle.markup.contains(">+</mo>"))
        XCTAssertEqual(bundle.markup.components(separatedBy: ">x</mi>").count - 1, 2)
        if let directory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_ARTIFACT_DIR"] {
            try Data(bundle.markup.utf8).write(to: URL(fileURLWithPath: directory).appendingPathComponent("public-macro-presentation.mathml"))
            try Data(bundle.css.utf8).write(to: URL(fileURLWithPath: directory).appendingPathComponent("public-macro-presentation.css"))
        }
        guard case .unsupported = try exporter.export(result.notation, target: .presentationW23) else { return XCTFail("Legacy route must reject macro producer") }
        guard case .unsupported = try exporter.exportMacro(result, target: .candidate2025) else { return XCTFail("Wrong target must reject") }
    }
}
