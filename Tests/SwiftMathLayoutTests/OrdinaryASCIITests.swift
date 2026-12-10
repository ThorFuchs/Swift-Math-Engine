import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class OrdinaryASCIITests: XCTestCase {
    private struct AuditEntry: Encodable {
        let context: String
        let expected: C05Support.Metric
        let actualTeXDepthHeightItalicSkewAdvance: [Double]
        let nativeGlyph: UInt16
        let nativeAdvancePoints: Double
        let nativeInkXYWHPoints: [Double]
        let fontUse: NativeFontUseEvidence
        let request: CompileRequest
        let compilation: CompilationAvailability
        let layout: LayoutResult
        let physicalThread: UInt64
    }
    private struct FocusEntry: Encodable {
        let context: String
        let control: C05Support.Focus
        let request: CompileRequest
        let compilation: CompilationAvailability
        let layout: LayoutResult
        let physicalThread: UInt64
    }



}
