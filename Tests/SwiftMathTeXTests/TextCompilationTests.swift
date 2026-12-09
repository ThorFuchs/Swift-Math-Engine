import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

final class TextCompilationTests: XCTestCase {
    private func request(_ text: String) throws -> TextCompileRequest {
        let source = SourceDocument(key: .init(documentID: "text-public", revision: 1),
                                    text: text, profile: .katex0191TextV1)
        let compile = try CompileRequest(sources: .init(primary: source), registry: W24Contract.sourceRegistry, mode: .inline)
        return try TextCompileRequest(compile: compile)
    }

    func testPublicTextCompileRetainsOwnerAndMathWithoutOldRouteAuthority() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        for text in [#"\text{speed $v$ is positive}"#, #"x + \text{ meters} = y"#] {
            let input = try request(text)
            guard case .compiled(let compilation) = try compiler.compileText(input) else {
                return XCTFail("Expected bounded text source compilation")
            }
            let inspection = compilation.inspection
            XCTAssertEqual(inspection.request, input)
            XCTAssertTrue(inspection.draft.nodes.contains { if case .scope = $0.textIntent { true } else { false } })
            if text.contains("$") {
                XCTAssertTrue(inspection.draft.nodes.contains { if case .mathTransition = $0.textIntent { true } else { false } })
            }
            XCTAssertThrowsError(try ValidatedNotationDocument(inspection.draft))
            let saved = try JSONEncoder().encode(inspection)
            XCTAssertEqual(try JSONDecoder().decode(TextCompilationInspection.self, from: saved), inspection)
            guard case .rejected = try compiler.compile(input.compile) else { return XCTFail("Old compiler route accepted the text profile") }
        }
    }

    func testMalformedTextDoesNotLeakIntoNextRequest() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        guard case .rejected = try compiler.compileText(request(#"\text{bad $x}"#)) else {
            return XCTFail("Unclosed transition was accepted")
        }
        guard case .compiled = try compiler.compileText(request(#"\text{ok}"#)) else {
            return XCTFail("Next request did not recover")
        }
    }
}
