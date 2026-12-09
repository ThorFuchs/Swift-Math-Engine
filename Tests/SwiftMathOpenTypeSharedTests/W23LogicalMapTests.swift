import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w23LogicalEnvelopeMatchesExactResourceAndDoesNotAlterOldSelections() throws {
    struct Envelope: Decodable {
        let revision: String
        let sourceRegistry: RegistryIdentity
        let sourceProfile: SourceProfile
        let pin: String
        let logicalScalars: [UInt32]
    }
    let data = try OpenTypeMathResources.w23LogicalMapData()
    let map = try JSONDecoder().decode(Envelope.self, from: data)
    #expect(map.revision == OpenTypeW23Contract.logicalMapRevision)
    #expect(map.sourceRegistry == (try W23Contract.sourceRegistry))
    #expect(map.sourceProfile == .katex0191 && map.pin == W23Contract.katexCommit)
    #expect(map.logicalScalars == OpenTypeW23Contract.logicalScalars.sorted())
    #expect(map.logicalScalars.count == Set(map.logicalScalars).count)
    #expect(!map.logicalScalars.contains { (0xE000...0xF8FF).contains($0)
        || (0xF0000...0xFFFFD).contains($0) || (0x100000...0x10FFFD).contains($0) })
    // Ordinary delimiters, mathematical italic Greek and symbolic operators
    // belong to the declared logical envelope; a font cmap never supplies it.
    for value: UInt32 in [0x28, 0x29, 0x1D6FC, 0x1D465, 0x2211, 0x220F, 0x222B] {
        #expect(OpenTypeW23Contract.logicalScalars.contains(value))
    }
    #expect(!OpenTypeMathContract.semanticScalars.contains(0x2211))
    #expect(try OpenTypeMathContract.semanticMapIdentity(for: .openTypeO3)
        != OpenTypeW23Contract.logicalMapIdentity)
}

@Test func w23AtomSelectionDoesNotWidenTheHistoricalConstructorOrWire() throws {
    let id = NodeID(rawValue: 1)
    let old = try OpenTypeSemanticAtom(nodeID: id, scalars: [0x1D465], atomClass: .ordinary, variant: .italic)
    let object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
    #expect(object["selection"] == nil)
    #expect(try JSONDecoder().decode(OpenTypeSemanticAtom.self, from: InspectionEncoding.encode(old)) == old)
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticAtom(nodeID: id, scalars: [0x2211], atomClass: .operator, variant: .normal)
    }
    let selected = try OpenTypeW23Contract.logicalMapIdentity
    let sum = try OpenTypeSemanticAtom(nodeID: id, scalars: [0x2211], atomClass: .operator,
        variant: .normal, selection: selected)
    #expect(try JSONDecoder().decode(OpenTypeSemanticAtom.self, from: InspectionEncoding.encode(sum)) == sum)
    for scalars: [UInt32] in [[0xE000], [0x1F642], []] {
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: id, scalars: scalars, atomClass: .ordinary,
                variant: .normal, selection: selected)
        }
    }
    let forged = try RegistryIdentity(revision: selected.revision, digest: SHA256Digest(String(repeating: "0", count: 64)))
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticAtom(nodeID: id, scalars: [0x2211], atomClass: .operator, variant: .normal, selection: forged)
    }
}

@Test func w23ResourceDescriptorKeepsPhysicalIdentityAndSeparatesTheNewMap() throws {
    let old = try OpenTypeMathResourceIdentity.stixO3(), selected = try OpenTypeMathResourceIdentity.stixW23()
    #expect(selected.font == old.font && selected.mathSHA256 == old.mathSHA256)
    #expect(selected.semanticMap == (try OpenTypeW23Contract.logicalMapIdentity))
    #expect(selected.manifestSHA256 != old.manifestSHA256)
    #expect(try OpenTypeMathResources.stixW23Data() == OpenTypeMathResources.stixData())
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: selected.revision, font: selected.font,
            mathSHA256: selected.mathSHA256, manifestSHA256: old.manifestSHA256,
            decoderRevision: selected.decoderRevision, devicePolicy: selected.devicePolicy,
            semanticMap: selected.semanticMap)
    }
}
