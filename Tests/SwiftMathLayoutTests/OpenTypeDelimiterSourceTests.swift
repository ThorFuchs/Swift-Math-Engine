import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Actual B source/projector + same physical C owner. No Core export, Quartz/PDF,
/// optical comparison or timing claim is made by these package functions.
final class OpenTypeDelimiterSourceTests: XCTestCase {
    private func owner(count: Int = 128) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixO3Data(),identity:.stixO3(),profile:.openTypeO3,maximumRequests:count)
    }
    private func required(_ evaluation: OpenTypeLayoutEvaluation) throws -> LayoutResult {
        guard case .laidOut(let result) = evaluation.outcome else { throw ContractError.invalid("C18 required real source layout unavailable") }
        return result
    }
    private func tall(_ levels: Int = 4) -> String {
        var source = "x"
        for _ in 0..<levels { source = "\\dfrac{"+source+"}{"+source+"}" }
        return source
    }







}
