import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Focused old/refined delta. Historical full-font executions remain separate.
final class RefinedDotlessConvergenceTests: XCTestCase {
    struct Row: Decodable { let id, source: String }
    struct Inputs: Decodable { let records: [Row] }
    struct Gaps: Decodable { let rows: [Row] }
    struct Outcome: Encodable { let id, source, mode, context, outcome: String; let size: Double }


}
