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

/// Real B compilation/projection and creating-thread C preparation/layout.
/// These package cases do not invoke Core, D drawing, PDF decoding or comparison.
final class OpenTypeW18LiveTests: XCTestCase {
    private struct Recorded: Encodable {
        let kind = "Actual package B source/projection/C preparation/layout; Core/drawing/comparison notRun"
        let testedSource: String
        let source: String
        let token: RequestToken
        let projection: OpenTypeSemanticProjection
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let creatingPhysicalThread: UInt64
        let ownerID: UUID
        let metricsRevision, layoutPolicy, providerRevision: String
    }

    private func owner(_ profile: LayoutProfile, count: Int = 256) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixData(),identity:.stixO1(),profile:profile,maximumRequests:count)
    }
    private func runs(_ result: LayoutResult) -> [GlyphRun] {
        result.displayList.operations.compactMap { if case .glyphs(let run) = $0 { return run }; return nil }
    }

}
