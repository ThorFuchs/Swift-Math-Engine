import Foundation
import Testing
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26DotlessSuccessorAddsExactlyTwoMeaningsWithoutChangingFrozenResources() throws {
    struct Map: Decodable { let logicalScalars: [UInt32] }
    let old = try JSONDecoder().decode(Map.self, from: OpenTypeMathResources.w25LogicalMapData())
    let new = try JSONDecoder().decode(Map.self, from: OpenTypeMathResources.w26DotlessLogicalMapData())
    #expect(old.logicalScalars.count == 1128)
    #expect(new.logicalScalars.count == 1130)
    #expect(Set(new.logicalScalars).subtracting(old.logicalScalars) == [0x1D6A4, 0x1D6A5])
    #expect(Set(old.logicalScalars).subtracting(new.logicalScalars).isEmpty)
    #expect(Set(new.logicalScalars) == OpenTypeW26DotlessContract.logicalScalars.subtracting(SymbolAtomContract.katexExtensionScalars))
    #expect(try OpenTypeMathResources.stixW26DotlessData() == OpenTypeMathResources.stixW26DecorationsData())
    #expect(OpenTypeW26DotlessContract.delimiterIDs == OpenTypeW25Contract.delimiterIDs)
    #expect(!OpenTypeW25Contract.logicalScalars.contains(0x1D6A4))
    #expect(!OpenTypeW26AccentContract.logicalScalars.contains(0x1D6A5))
    #expect(!OpenTypeW26DecorationContract.logicalScalars.contains(0x1D6A4))
    let resource = try OpenTypeW26DotlessContract.resources
    #expect(resource.font.features.isEmpty)
    #expect(try resource.semanticMap != OpenTypeW25Contract.logicalMapIdentity)
    #expect(try resource != OpenTypeW26DecorationContract.resources)
}

@Test func w26DotlessSelectionRejectsRetagsAndUnselectedScalars() throws {
    let map = try OpenTypeW26DotlessContract.logicalMapIdentity
    for scalar in [UInt32(0x1D6A4), 0x1D6A5] {
        let atom = try OpenTypeSemanticAtom(nodeID: .init(rawValue: 0), scalars: [scalar],
            atomClass: .ordinary, variant: .italic, selection: map)
        #expect(atom.scalars == [scalar])
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: .init(rawValue: 0), scalars: [scalar],
                atomClass: .ordinary, variant: .italic, selection: OpenTypeW24Contract.logicalMapIdentity)
        }
    }
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticAtom(nodeID: .init(rawValue: 0), scalars: [0x1D6A6],
            atomClass: .ordinary, variant: .italic, selection: map)
    }
    let old = try OpenTypeW26DecorationContract.resources
    let new = try OpenTypeW26DotlessContract.resources
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: old.revision, font: old.font,
            mathSHA256: old.mathSHA256, manifestSHA256: old.manifestSHA256,
            decoderRevision: old.decoderRevision, devicePolicy: old.devicePolicy, semanticMap: map)
    }
    var wire = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(new)) as? [String: Any])
    wire["semanticMap"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old.semanticMap))
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(OpenTypeMathResourceIdentity.self, from: JSONSerialization.data(withJSONObject: wire))
    }
}
