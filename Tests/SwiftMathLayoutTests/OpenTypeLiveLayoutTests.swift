import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Actual B source -> real C projection/preparation/layout. No D drawing or
/// optical result is inferred. Requires E's explicit test resource dependency.
final class OpenTypeLiveLayoutTests: XCTestCase {
    private func owner(_ count: Int = 1) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixData(),identity:.stixO1(),maximumRequests:count)
    }
    private func request(_ doc: ValidatedNotationDocument, _ owner: OpenTypeFontProvider) throws -> LayoutRequest {
        try .init(notation:doc,profile:.openTypeO1,nominalSize:DrawingPoints(20),resources:owner.closure)
    }
}
