import Foundation
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX




@Test func w18FinitePoliciesDoNotActivateGenericOpenTypeOrChangeResources() throws {
    #expect(try OpenTypeMathContract.layoutPolicy(for: .openTypeO1) == "W17.C.opentype-scripts.v1")
    #expect(try OpenTypeMathContract.metricsRevision(for: .openTypeO1) == "W17.C.opentype-metrics.v1")
    #expect(try OpenTypeMathContract.layoutPolicy(for: .openTypeO1V2) != OpenTypeMathContract.layoutPolicy(for: .openTypeO2))
    #expect(try OpenTypeMathContract.metricsRevision(for: .openTypeO1V2) == OpenTypeMathContract.metricsRevision(for: .openTypeO2))
    #expect(throws: (any Error).self) { try OpenTypeMathContract.layoutPolicy(for: .openTypeV1) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.projectionProducer(for: .katex019) }
    #expect(try OpenTypeMathResourceIdentity.stixO1().semanticMap == OpenTypeMathContract.semanticMapIdentity)
    #expect(OpenTypeMathContract.semanticScalars.count == 69)
}

