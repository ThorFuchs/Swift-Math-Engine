import Foundation
import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathNotation
import SwiftMathStructural

final class AlphabetDigitProjectionTests: XCTestCase {
    func testAuthenticatedAlphabetDigitsProjectToOriginalLogicalValues() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for command in ["mathit", "mathsfit", "mathfrak", "frak"] {
            let text = "\\" + command + "{0123456789}"
            let source = SourceDocument(key: .init(documentID: command, revision: 1), text: text, profile: W24Contract.sourceProfile)
            let request = try MacroCompileRequest(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline, budgets: .init()), selection: .sharedV15)
            guard case .compiled(let compilation) = try engine.compileMacro(request) else { XCTFail(text); continue }
            let expectedFace: KaTeXFontFace = command == "mathit" ? .mainItalic : command == "mathsfit" ? .sansItalic : .frakturRegular
            let digits = compilation.inspection.draft.nodes.filter { $0.fontRecipe?.source.role == .number }
            XCTAssertEqual(digits.count, 10, command)
            for (index, node) in digits.enumerated() {
                let recipe = try XCTUnwrap(node.fontRecipe)
                XCTAssertEqual(recipe.physicalFace, expectedFace, command)
                XCTAssertEqual(recipe.logicalText, String(index), command)
                XCTAssertEqual(recipe.physicalScalar, UInt32(48 + index), command)
                for span in node.origin.spans { try source.validate(span) }
            }
            let projection = try SharedOpenTypeTextProjector().project(compilation)
            XCTAssertEqual(projection.atoms.flatMap(\.scalars), Array("0123456789".unicodeScalars.map(\.value)), command)
            XCTAssertThrowsError(try OpenTypeSemanticProjector().projectMacro(compilation), "The single-font path must not silently erase the selected face")

        }
    }
    func testModifiedRecipeAndMissingResourceAreRejected() throws {
        let original = try XCTUnwrap(FontStyleContract.recipes.first { $0.requestedAlphabet == .textItalic && $0.source.text == "0" })
        XCTAssertTrue(StyledDigitContract.admits(original))
        let encoded = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["physicalScalar"] = 49
        let changed = try JSONDecoder().decode(FontAtomRecipe.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertFalse(StyledDigitContract.admits(changed))
        let identity = try OpenTypeW26DotlessContract.resources
        let fonts = try [identity.font] + OpenTypeTextFace.stixFaces.map { try $0.resource() } + StyledDigitContract.resources()
        XCTAssertNoThrow(try FontClosure(resolution: .openTypeSharedMathTextStyledDigits(identity), fonts: fonts, stage: .observed))
        XCTAssertThrowsError(try FontClosure(resolution: .openTypeSharedMathTextStyledDigits(identity), fonts: Array(fonts.dropLast()), stage: .observed))
    }

    func testCallerMacroDigitsRetainDefinitionAndInvocationSources() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "caller-expression", revision: 1), text: #"\frac{\Digits}{2}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "caller-definition", revision: 2), text: #"\def\Digits{\mathit{0123456789}}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected macro digits") }
        let digits = compilation.inspection.draft.nodes.filter { $0.fontRecipe?.requestedAlphabet == .textItalic && $0.fontRecipe?.source.role == .number }
        XCTAssertEqual(digits.count, 10)
        for node in digits {
            XCTAssertTrue(node.origin.spans.contains { $0.source == primary.key })
            XCTAssertTrue(node.origin.spans.contains { $0.source == definition.key })
        }
        XCTAssertEqual(compilation.request.compile.sources.primary.text, primary.text)
    }

}
