import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class MacroExtendedFractionTests: XCTestCase {
    private func request(_ text: String, _ registry: RegistrySnapshot, selection: MacroSelection = .sharedV15) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "extended-fraction", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                       mode: .inline, budgets: .init()), selection: selection)
    }

    func testExtendedFractionsComposeWithMacrosAndPreserveOrigins() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let cases: [(String, FeatureFractionCommand)] = [
            (#"x^\cfrac{1}{\frac{x}{y}}z"#, .cfrac),
            (#"\def\f#1#2{\cfrac{#1}{#2}}\f{x}{y}z"#, .cfrac),
            (#"\genfrac{(}{)}{0pt}{1}{x}{\sqrt{y}}z"#, .genfrac),
            (#"\genfrac{}{}{1pt}{}{x}{y}z"#, .genfrac),
            (#"x^\genfrac{(}{)}1pt1{x}{y}z"#, .genfrac),
            (#"\def\s{1pt}\genfrac{}{}{\s}{}{x}{y}z"#, .genfrac),
            (#"\def\D{(}\genfrac{\D}{)}{0pt}{1}{x}{y}z"#, .genfrac),
            (#"\def\g#1#2{\genfrac{(}{)}{0pt}{1}{#1}{#2}}\g{x}{y}z"#, .genfrac),
            (#"{x+1\over y}z"#, .over), (#"{\over y}z"#, .over), (#"{x\over}z"#, .over),
            (#"\frac{{x\over y}}{\cfrac{1}{y}}z"#, .over),
            (#"{x\choose{y+1}}z"#, .choose),
            (#"\def\f#1#2{{#1\over#2}}\f{x}{y}z"#, .over),
            (#"{x\atop y}z"#, .atop), (#"{x\brace y}z"#, .brace),
            (#"{x\brack y}z"#, .brack), (#"{x\above 1pt y}z"#, .above),
            (#"\def\f#1#2{{#1\above 1pt #2}}\f{x}{y}z"#, .above)
        ]
        for (text, command) in cases {
            let input = try request(text, registry)
            let result = try engine.compileMacro(input)
            guard case .compiled(let compilation) = result else {
                XCTFail("Expected \(text), got \(result)"); continue
            }
            let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.generalizedFractionIntent?.command == command }, text)
            let provenance = try XCTUnwrap(node.generalizedFractionIntent?.macroProvenance, text)
            let roles = provenance.arguments.map(\.role)
            XCTAssertEqual(roles, command == .genfrac ? [.leftDelimiter, .rightDelimiter, .thickness, .style, .numerator, .denominator]
                           : command == .above ? [.thickness, .numerator, .denominator] : [.numerator, .denominator], text)
            let trace = compilation.inspection.trace
            XCTAssertTrue(trace.originals.contains { $0.id == provenance.commandTokenID && $0.spelling == command.command }
                          || trace.generated.contains { $0.id == provenance.commandTokenID && $0.spelling == command.command }, text)
            let tokenIDs = Set(trace.originals.map(\.id) + trace.generated.map(\.id))
            XCTAssertTrue(provenance.metadataTokenIDs.flatMap { $0 }.allSatisfy { tokenIDs.contains($0) }, text)
            if text.hasPrefix(#"\def\s"#) || text.hasPrefix(#"\def\D"#) {
                let generatedIDs = Set(trace.generated.map(\.id))
                XCTAssertTrue(provenance.metadataTokenIDs.flatMap { $0 }.contains { generatedIDs.contains($0) }, text)
            }
            if text.hasPrefix(#"\def\f"#) || text.hasPrefix(#"\def\g"#) {
                XCTAssertTrue(trace.generated.contains { $0.id == provenance.commandTokenID }, text)
                XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft),
                                     "Inspection data alone must not authenticate a macro result")
            }
            if command == .cfrac { XCTAssertEqual(node.generalizedFractionIntent?.style, .display, text) }
            if command == .above {
                XCTAssertEqual(node.generalizedFractionIntent?.thickness, .explicit(.init(value: 1, unit: .pt)), text)
                XCTAssertEqual(node.generalizedFractionIntent?.thicknessOrigin?.spans, provenance.arguments.first?.origin.spans, text)
            }
            if text == #"\genfrac{(}{)}{0pt}{1}{x}{\sqrt{y}}z"# {
                XCTAssertEqual(node.generalizedFractionIntent?.style, .text)
                XCTAssertEqual(node.generalizedFractionIntent?.leftDelimiterID, "(")
                XCTAssertEqual(node.generalizedFractionIntent?.rightDelimiterID, ")")
                XCTAssertEqual(node.generalizedFractionIntent?.thickness, .explicit(.init(value: 0, unit: .pt)))
            }
            for argument in provenance.arguments { for span in argument.origin.spans { try input.compile.sources.primary.validate(span) } }
            XCTAssertFalse(node.origin.spans.isEmpty, text)
            for span in node.origin.spans { try input.compile.sources.primary.validate(span) }
            XCTAssertTrue(node.origin.spans.allSatisfy { $0.end <= text.utf8.count - 1 }, text)
            XCTAssertTrue(compilation.inspection.draft.nodes.contains {
                if case .atom(let value, _, _, _) = $0.kind { return value == "z" && $0.origin.spans.contains { $0.start == text.utf8.count - 1 } }
                return false
            }, text)
            XCTAssertTrue(compilation.inspection.trace.events.contains {
                if case .structure(let id, _, _) = $0 { return id == node.id }; return false
            }, text)
            let exported = try engine.exportMacro(compilation)
            guard case .exported(let output) = exported else {
                XCTFail("Expected MathML for \(text): \(exported)"); continue
            }
            XCTAssertTrue(output.markup.contains("<mfrac"), text)
        }
    }

    func testMalformedFractionsRejectAndFollowingCompilationRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for text in [#"\cfrac{x}"#, #"\genfrac{(}{)}{1qq}{0}{x}{y}"#, #"\frac\genfrac{(}{)}{0pt}{0}{x}{y}z"#,
                     #"{x\over y\over z}"#, #"\genfrac{(}{)}{0pt}{0}{x}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry)) else {
                XCTFail("Expected rejection for \(text)"); continue
            }
        }
        for text in [#"\cfrac{x}{y}"#, #"\genfrac{}{}{}{0}{x}{y}"#, #"{x\over y}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry, selection: .sharedV14)) else {
                XCTFail("Older selection unexpectedly admitted \(text)"); continue
            }
        }
        guard case .compiled = try engine.compileMacro(request(#"{x\over y}z"#, registry)) else {
            return XCTFail("A valid request must recover after failure")
        }
    }
}
