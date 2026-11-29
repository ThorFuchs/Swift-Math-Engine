import Foundation
import Testing
import RhoeMathModel
@testable import RhoeMathLayout

struct OpenTypeW25InspectionWireTests {
    @Test func absentFixedDiagnosticsKeepTheExistingInspectionKeys() throws {
        let evaluation = OpenTypeLayoutEvaluation(outcome:.unsupported([]),delimiterSelections:[])
        let bytes = try JSONEncoder().encode(evaluation)
        let decoded = try JSONSerialization.jsonObject(with:bytes)
        let object = try #require(decoded as? [String:Any])
        #expect(Set(object.keys) == Set(["outcome","delimiterSelections"]))
    }
}
