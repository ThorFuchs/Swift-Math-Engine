import XCTest
import SwiftMathEngine
import SwiftMathUI

final class SwiftMathUITests: XCTestCase {
    @MainActor func testCompiledExpressionCreatesView() throws {
        let expression = try MathEngine().compile("x+1")
        _ = MathView(expression: expression)
    }
}
