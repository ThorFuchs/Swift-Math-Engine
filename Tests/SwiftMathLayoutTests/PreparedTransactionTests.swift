import XCTest
import Darwin
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class PreparedTransactionTests: XCTestCase {
    private final class BorrowedAttempt {
        let owner:KaTeXPreparedTransaction
        let request:LayoutRequest
        init(_ owner:KaTeXPreparedTransaction,_ request:LayoutRequest) {self.owner=owner;self.request=request}
    }
    private func firstClosure(_ results: [NativeOutcome]) throws -> FontClosure {
        guard case .laidOut(let result) = results[0] else { throw ContractError.invalid("Missing layout") }
        return result.request.resources
    }
}
