import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w25ResourcesKeepPhysicalBytesAndSeparateStructuralSelection() throws {
    struct Envelope: Decodable {
        let revision: String
        let sourceRegistry: RegistryIdentity
        let sourceProfile: SourceProfile
        let pin: String
        let logicalScalars: [UInt32]
    }
    let old = try OpenTypeMathResourceIdentity.stixW24()
    let value = try OpenTypeMathResourceIdentity.stixW25()
    #expect(value.font == old.font && value.mathSHA256 == old.mathSHA256)
    #expect(value.manifestSHA256 != old.manifestSHA256 && value.semanticMap != old.semanticMap)
    #expect(try JSONDecoder().decode(OpenTypeMathResourceIdentity.self,
        from: InspectionEncoding.encode(value)) == value)
    #expect(try OpenTypeMathResources.stixW25Data() == OpenTypeMathResources.stixW24Data())
    let map = try JSONDecoder().decode(Envelope.self, from: OpenTypeMathResources.w25LogicalMapData())
    #expect(map.sourceRegistry == (try W24Contract.sourceRegistry))
    #expect(map.sourceProfile == W24Contract.sourceProfile && map.pin == W24Contract.katexCommit)
    #expect(map.logicalScalars == OpenTypeW25Contract.logicalScalars.subtracting(SymbolAtomContract.katexExtensionScalars).sorted())
    #expect(map.logicalScalars.count == 1128 && Set(map.logicalScalars).count == 1128)
    #expect(OpenTypeW24Contract.logicalScalars.count == 1117 + SymbolAtomContract.katexExtensionScalars.count)
}

@Test func w25DescriptorRejectsOldOrRehashedForeignResourceTuple() throws {
    let value = try OpenTypeMathResourceIdentity.stixW25()
    let old = try OpenTypeMathResourceIdentity.stixW24()
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: value.revision, font: value.font,
            mathSHA256: value.mathSHA256, manifestSHA256: old.manifestSHA256,
            decoderRevision: value.decoderRevision, devicePolicy: value.devicePolicy,
            semanticMap: value.semanticMap)
    }
    let forged = try RegistryIdentity(revision: value.semanticMap.revision,
        digest: SHA256Digest(String(repeating: "0", count: 64)))
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: value.revision, font: value.font,
            mathSHA256: value.mathSHA256, manifestSHA256: value.manifestSHA256,
            decoderRevision: value.decoderRevision, devicePolicy: value.devicePolicy,
            semanticMap: forged)
    }
    #expect(try OpenTypeMathContract.semanticMapIdentity(for: .openTypeW24) == old.semanticMap)
}

@Test func structuralLogicalAccentEnvelopeStaysOutsideW24AndAdmitsNoPrivateGlyphs() throws {
    let selected = try OpenTypeW26DotlessContract.logicalMapIdentity
    let id = NodeID(rawValue: 1)
    for scalar in OpenTypeW25Contract.accentScalars {
        let atom = try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary,
            variant: .normal, selection: selected)
        #expect(try JSONDecoder().decode(OpenTypeSemanticAtom.self,
            from: InspectionEncoding.encode(atom)) == atom)
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary,
                variant: .normal, selection: OpenTypeW24Contract.logicalMapIdentity)
        }
    }
    for scalar: UInt32 in [0xE020,0xF0000,0x1F642] {
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary,
                variant: .normal, selection: selected)
        }
    }
}
