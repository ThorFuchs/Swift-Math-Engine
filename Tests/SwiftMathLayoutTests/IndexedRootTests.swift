import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class IndexedRootTests: XCTestCase {
    private func radical(_ notation: ValidatedNotationDocument) throws -> (NodeID, NodeID?) {
        let root = try XCTUnwrap(notation.draft.nodes.first { $0.id == notation.draft.root })
        guard case .radical(let body, let index) = root.kind else { throw ContractError.invalid("Control root is not radical") }
        return (body, index)
    }





}
