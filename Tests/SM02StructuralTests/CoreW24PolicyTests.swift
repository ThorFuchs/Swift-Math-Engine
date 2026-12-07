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

    func testCoreSuccessorKeepsHistoricalRefusalAndIdentity() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let source = SourceDocument(key: .init(documentID: "current-macro", revision: 1), text: #"\sum_{i}^{n}"#, profile: W24Contract.sourceProfile)
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .display)
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let current) = try engine.compileMacro(.init(compile: request, selection: .sharedV15)) else { return XCTFail("Compilation failed") }
        let old = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .coreW24)
        guard case .unsupported = try old.exportMacro(current, target: .candidate2025) else { return XCTFail("Historic policy must still refuse the operator") }
        let successor = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .core2025V2)
        XCTAssertEqual(successor.producerRevision(for: .candidate2025), CoreExporter.core2025V2Revision)
        XCTAssertNotEqual(CoreExporter.coreW24Revision, CoreExporter.core2025V2Revision)
        guard case .exported(let output) = try successor.exportMacro(current, target: .candidate2025) else { return XCTFail("Successor must export the admitted operator") }
        XCTAssertTrue(output.markup.contains("<munderover")); XCTAssertTrue(output.css.isEmpty)
        let wrong = CoreExporter(registry: try .firstSlice(), middleSpacing: .classlessMiddle, presentationPolicy: .core2025V2)
        guard case .unsupported(let errors) = try wrong.exportMacro(current, target: .candidate2025) else { return XCTFail("Foreign registry must be rejected") }
        XCTAssertTrue(errors.contains { $0.code == .resourceMismatch })
    }
}
