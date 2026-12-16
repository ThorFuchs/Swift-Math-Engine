import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

/// Each math face has one resource identity and one manifest; both faces share the logical map.
@Test func everyFaceHasOneManifestNamingItsFontMapAndRoles() throws {
    struct Manifest: Decodable {
        struct File: Decodable { let path: String; let sha256: String? }
        struct Map: Decodable { let path: String; let digest: String; let revision: String }
        let revision: String
        let font: File
        let logicalMap: Map
        let physicalRoles: File
        let decorationRoles: File
        let sourceRegistry: RegistryIdentity
    }
    let map = try OpenTypeDotlessContract.logicalMapIdentity
    for face in OpenTypeMathFace.allCases {
        let identity = try OpenTypeMathResourceIdentity.packaged(face)
        #expect(try identity.face == face && identity.font == face.font())
        #expect(identity.revision == face.resourceRevision && identity.manifestSHA256.hex == face.manifestSHA256)
        #expect(identity.semanticMap == map && identity.font.features.isEmpty)
        #expect(try JSONDecoder().decode(OpenTypeMathResourceIdentity.self, from: InspectionEncoding.encode(identity)) == identity)
        #expect(try OpenTypeMathResourceIdentity.selected(for: .openTypeSharedText, face: face) == identity)

        let manifest = try JSONDecoder().decode(Manifest.self, from: OpenTypeMathResources.layoutManifestData(face))
        #expect(manifest.revision == face.resourceRevision)
        #expect(try manifest.font.path == face.fontResourceName + ".otf" && manifest.font.sha256 == face.font().binarySHA256.hex)
        #expect(manifest.logicalMap.path == "LOGICAL-MAP.json" && manifest.logicalMap.digest == map.digest.hex
                && manifest.logicalMap.revision == map.revision)
        #expect(manifest.physicalRoles.path == face.resourcePrefix + "ACCENT-ROLES.json"
                && manifest.physicalRoles.sha256 == face.accentRoles.sha256)
        #expect(manifest.decorationRoles.path == face.resourcePrefix + "DECORATION-ROLES.json"
                && manifest.decorationRoles.sha256 == face.decorationRoles.sha256)
        #expect(manifest.sourceRegistry == (try SourceContract.sourceRegistry))
        #expect(try OpenTypeMathResources.mathData(face).count > 0)
    }
    #expect(try OpenTypeMathResourceIdentity.packaged(.stixTwo) != OpenTypeMathResourceIdentity.packaged(.ibmPlex))
}

@Test func identityRejectsAnotherFacesManifestOrAForgedMap() throws {
    let stix = try OpenTypeMathResourceIdentity.packaged(.stixTwo), plex = try OpenTypeMathResourceIdentity.packaged(.ibmPlex)
    func rebuilt(revision: String? = nil, font: FontResource? = nil, manifest: SHA256Digest? = nil,
                 map: RegistryIdentity? = nil) throws -> OpenTypeMathResourceIdentity {
        try OpenTypeMathResourceIdentity(revision: revision ?? stix.revision, font: font ?? stix.font, mathSHA256: stix.mathSHA256,
            manifestSHA256: manifest ?? stix.manifestSHA256, decoderRevision: stix.decoderRevision,
            devicePolicy: stix.devicePolicy, semanticMap: map ?? stix.semanticMap)
    }
    #expect(try rebuilt() == stix)
    #expect(throws: (any Error).self) { try rebuilt(manifest: plex.manifestSHA256) }
    #expect(throws: (any Error).self) { try rebuilt(revision: plex.revision) }
    #expect(throws: (any Error).self) { try rebuilt(font: plex.font) }
    let forged = try RegistryIdentity(revision: stix.semanticMap.revision, digest: SHA256Digest(String(repeating: "0", count: 64)))
    #expect(throws: (any Error).self) { try rebuilt(map: forged) }
}

@Test func theLogicalMapListsExactlyTheAdmittedScalars() throws {
    struct Map: Decodable {
        let revision: String
        let sourceRegistry: RegistryIdentity
        let sourceProfile: SourceProfile
        let pin: String
        let logicalScalars: [UInt32]
    }
    let map = try JSONDecoder().decode(Map.self, from: OpenTypeMathResources.logicalMapData())
    #expect(map.revision == OpenTypeDotlessContract.logicalMapRevision)
    #expect(map.sourceRegistry == (try SourceContract.sourceRegistry))
    #expect(map.sourceProfile == SourceContract.sourceProfile && map.pin == SourceContract.katexCommit)
    #expect(map.logicalScalars.count == 1130 && Set(map.logicalScalars).count == 1130)
    #expect(Set(map.logicalScalars) == OpenTypeDotlessContract.logicalScalars.subtracting(SymbolAtomContract.katexExtensionScalars))
    #expect(OpenTypeDotlessContract.logicalScalars.isSuperset(of: OpenTypeStructuralContract.accentScalars.union([0x1D6A4, 0x1D6A5])))
}

@Test func semanticAtomsNameTheOneLogicalMap() throws {
    let selected = try OpenTypeDotlessContract.logicalMapIdentity
    let id = NodeID(rawValue: 1)
    for scalar in OpenTypeStructuralContract.accentScalars.union([0x1D6A4, 0x1D6A5]) {
        let atom = try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary, variant: .normal, selection: selected)
        #expect(try JSONDecoder().decode(OpenTypeSemanticAtom.self, from: InspectionEncoding.encode(atom)) == atom)
        let other = try RegistryIdentity(revision: "W24.E.logical-everyday-envelope.v2",
            digest: SHA256Digest("dd620d6383a0111efad4cf848fdfb45dab8fd22249467fd3fac6860f9126a313"))
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary, variant: .normal, selection: other)
        }
    }
    for scalar: UInt32 in [0xE020, 0xF0000, 0x1F642, 0x1D6A6] {
        #expect(throws: (any Error).self) {
            try OpenTypeSemanticAtom(nodeID: id, scalars: [scalar], atomClass: .ordinary, variant: .normal, selection: selected)
        }
    }
}
