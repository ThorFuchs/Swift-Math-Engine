import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

final class DelimiterFenceRebuildTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .featuresPrimaryDotless,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }

    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                         key: String = "C21.fence-rebuild") throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(
            key: .init(documentID: "\(key).\(mode)", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode)
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("C21 required actual fence source did not compile")
        }
        XCTAssertEqual(document.draft.sources, request.sources)
        return document
    }





}
