import Foundation
import Testing
import SwiftMathModel

@Test func w26StructuralContextKeepsOldResourcesAndDistinctExecutionPolicy() throws {
    #expect(OpenTypeW26Contract.profile == .openTypeW25V2)
    #expect(LayoutProfile.openTypeW25.rawValue == "OpenTypeMath.W25.v1")
    #expect(OpenTypeW26Contract.profile.rawValue == "OpenTypeMath.W25.v2")
    #expect(try OpenTypeW26Contract.resources == OpenTypeMathResourceIdentity.stixW25())
    #expect(try OpenTypeW26Contract.logicalMapIdentity == OpenTypeW25Contract.logicalMapIdentity)
    #expect(OpenTypeW26Contract.logicalScalars == OpenTypeW25Contract.logicalScalars)
    #expect(!OpenTypeW26Contract.featureSubstitutionsAdmitted)
    #expect(try OpenTypeMathContract.projectionProducer(for:.openTypeW25V2) == OpenTypeW26Contract.projectionProducer)
    #expect(try OpenTypeMathContract.metricsRevision(for:.openTypeW25V2) == OpenTypeW26Contract.metricsRevision)
    #expect(try OpenTypeMathContract.layoutPolicy(for:.openTypeW25V2) == OpenTypeW26Contract.layoutPolicy)
    #expect(try OpenTypeMathContract.projectionProducer(for:.openTypeW25) == "W25.B.OpenType.structural.v1")
    #expect(try OpenTypeMathContract.metricsRevision(for:.openTypeW25) == "W25.C.opentype-metrics.structural.v1")
    #expect(try OpenTypeMathContract.layoutPolicy(for:.openTypeW25) == "W25.C.opentype-structural.v1")
    #expect(try OpenTypeMathContract.projectionProducer(for:.openTypeW25) != OpenTypeMathContract.projectionProducer(for:.openTypeW25V2))
    let encoded=try InspectionEncoding.encode(OpenTypeW26Contract.profile)
    #expect(try JSONDecoder().decode(LayoutProfile.self,from:encoded) == .openTypeW25V2)
}

@Test func w26StructuralContextDoesNotInventFontOrScalarAuthority() throws {
    let resources=try OpenTypeW26Contract.resources
    #expect(resources.manifestSHA256.hex == "d96dea0835c562d310025acef9613d30e4363b228f668104b7d122b4618a58e1")
    #expect(try JSONDecoder().decode(OpenTypeMathResourceIdentity.self,from:InspectionEncoding.encode(resources)) == resources)
    let forged=try RegistryIdentity(revision:resources.semanticMap.revision,digest:SHA256Digest(String(repeating:"0",count:64)))
    #expect(throws:(any Error).self) {
        try OpenTypeMathResourceIdentity(revision:resources.revision,font:resources.font,
            mathSHA256:resources.mathSHA256,manifestSHA256:resources.manifestSHA256,
            decoderRevision:resources.decoderRevision,devicePolicy:resources.devicePolicy,semanticMap:forged)
    }
    #expect(throws:(any Error).self) {
        try OpenTypeSemanticAtom(nodeID:NodeID(rawValue:1),scalars:[0xE020],atomClass:.ordinary,
            variant:.normal,selection:OpenTypeW26Contract.logicalMapIdentity)
    }
}
