import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

final class CoreW24PolicyTests: XCTestCase {
    func testCoreW24RejectsForeignRegistryAndKeepsHistoricalPolicy() throws {
        let first = try RegistrySnapshot.firstSlice()
        let source = SourceDocument(key: .init(documentID: "test", revision: 1), text: "x+1", profile: .katex019)
        let request = try CompileRequest(sources: .init(primary: source), registry: first.identity, mode: .inline)
        let engine = StructuralEngine(registry: first)
        guard case .compiled(let notation) = try engine.compile(request) else { return XCTFail("First-slice compilation failed") }
        let wrong = CoreExporter(registry: first, middleSpacing: .classlessMiddle, presentationPolicy: .coreW24)
        guard case .unsupported(let diagnostics) = try wrong.export(notation, target: .candidate2025) else {
            return XCTFail("Foreign registry must be rejected")
        }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceMismatch })
        let w24 = try RegistrySnapshot.w24EverydaySource()
        let historical = CoreExporter(registry: w24, middleSpacing: .classlessMiddle, presentationPolicy: .released)
        XCTAssertNil(historical.producerRevision(for: .candidate2025))
        let selected = CoreExporter(registry: w24, middleSpacing: .classlessMiddle, presentationPolicy: .coreW24)
        guard case .unsupported(let mismatched) = try selected.export(notation, target: .candidate2025) else {
            return XCTFail("Notation from a different registry must be rejected")
        }
        XCTAssertTrue(mismatched.contains { $0.code == .resourceMismatch && $0.message == "Core registry does not match notation" })
        XCTAssertEqual(selected.producerRevision(for: .candidate2025), CoreExporter.coreW24Revision)
        XCTAssertNil(selected.producerRevision(for: .presentationW23))
        let macroSource = SourceDocument(key: .init(documentID: "old-macro", revision: 1), text: "x+1", profile: W24Contract.sourceProfile)
        let macroRequest = try CompileRequest(sources: .init(primary: macroSource), registry: w24.identity, mode: .inline)
        let w24Engine = StructuralEngine(registry: w24, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let older) = try w24Engine.compileMacro(.init(compile: macroRequest, selection: .sharedV14)) else {
            return XCTFail("Older live macro compilation failed")
        }
        guard case .unsupported(let oldErrors) = try selected.exportMacro(older, target: .candidate2025) else {
            return XCTFail("The new Core policy must reject an unselected older macro producer")
        }
        XCTAssertTrue(oldErrors.contains { $0.code == .resourceMismatch && $0.message.contains("W24 Core") })
    }
}
