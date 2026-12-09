import Foundation
import SwiftMathModel

extension FixtureLibrary {
    /// Reviewed data only. This preserves the 227 parent objects and every old
    /// card association; it grants no W24 engine capability or default switch.
    package static func loadW24Canonical() throws -> Self {
        let catalog = try W24FixtureReferenceIntent.bytes("fixtures-w24-canonical")
        let outline = try W24FixtureReferenceIntent.bytes("fixture-outline-w24-canonical")
        guard NativeEvidenceDigest.bytes(catalog) == "f6ebc0e2fe6f033776515f690c84cdbc536f0a1e7cf0ce258984910ae678fc67",
              NativeEvidenceDigest.bytes(outline) == "21037b21fbb219b9dd5d9d29c5f0857d3585de171f51848ecfa2bd3577c7e858" else {
            throw CatalogError.invalid("Canonical235 original data bytes differ")
        }
        return try Self(snapshotData:catalog, outlineData:outline,
            admissionData:W24FixtureReferenceIntent.bytes("fixture-library-w24-canonical-admission"),
            preserving:loadE21FractionProfiles())
    }
    /// Same conserved235 data/outline, separate finite native-card association.
    /// The data-only W24 loader and all historical associations remain unchanged.
    package static func loadE25CurrentNative() throws -> Self {
        let old = try loadW24Canonical()
        let value = try Self(snapshotData:W24FixtureReferenceIntent.bytes("fixtures-w24-canonical"),
            outlineData:W24FixtureReferenceIntent.bytes("fixture-outline-w24-canonical"),
            admissionData:W24FixtureReferenceIntent.bytes("fixture-library-e25-current-native-admission"),
            preserving:loadE21FractionProfiles())
        guard value.identity.catalogSHA256 == old.identity.catalogSHA256,
              value.identity.projectionSHA256 == old.identity.projectionSHA256,
              value.identity.parent == old.identity.parent else {
            throw CatalogError.invalid("Current native association changed the conserved data lineage")
        }
        return value
    }

    /// Same frozen data, with a separately versioned, bounded structural card.
    package static func loadRC1Structural() throws -> Self {
        let old = try loadE25CurrentNative()
        let value = try Self(snapshotData: W24FixtureReferenceIntent.bytes("fixtures-w24-canonical"),
            outlineData: W24FixtureReferenceIntent.bytes("fixture-outline-w24-canonical"),
            admissionData: W24FixtureReferenceIntent.bytes("fixture-library-rc1-structural-admission"),
            preserving: loadE21FractionProfiles())
        var expected = old.admission.nativeCards
        let binding = try AdmittedNativeBinding(.rc1OpenTypeStructural)
        expected[binding.selection.rawValue] = binding.cardSHA256.hex
        guard value.identity.catalogSHA256 == old.identity.catalogSHA256,
              value.identity.projectionSHA256 == old.identity.projectionSHA256,
              value.identity.parent == old.identity.parent,
              value.admission.nativeCards == expected else {
            throw CatalogError.invalid("Structural association changed conserved library data or cards")
        }
        try value.validateNativeAssociation(binding)
        return value
    }

    /// Conserved fixture data and historical cards plus the six-case label candidate.
    package static func loadRC1BraceLabels() throws -> Self {
        let old = try loadRC1Structural()
        let value = try Self(snapshotData: W24FixtureReferenceIntent.bytes("fixtures-w24-canonical"),
            outlineData: W24FixtureReferenceIntent.bytes("fixture-outline-w24-canonical"),
            admissionData: W24FixtureReferenceIntent.bytes("fixture-library-rc1-brace-label-admission"),
            preserving: loadE21FractionProfiles())
        var expected = old.admission.nativeCards
        let binding = try AdmittedNativeBinding(.rc1OpenTypeBraceLabels)
        expected[binding.selection.rawValue] = binding.cardSHA256.hex
        guard value.identity.catalogSHA256 == old.identity.catalogSHA256,
              value.identity.projectionSHA256 == old.identity.projectionSHA256,
              value.identity.parent == old.identity.parent,
              value.admission.nativeCards == expected else {
            throw CatalogError.invalid("Brace-label association changed conserved library data or cards")
        }
        try value.validateNativeAssociation(binding)
        return value
    }
}

/// Source-derived comparison intent, separate from all observed stages. Saved
/// decoding revalidates the exact released sidecar and never supplies a live key.
package struct W24FixtureReferenceIntent: Codable, Sendable {
    package struct Entry: Codable, Sendable {
        package let fixtureID, source, sourceUTF8SHA256: String
        package let displayMode: Bool
        /// nil is unknown, including every inherited row in this new context.
        package let expected: String?
        package let basis: String
    }
    private struct Wire: Codable, Sendable {
        let revision: String
        let sourceRegistry: RegistryIdentity
        let sourceProfile: SourceProfile
        let nativeProfiles: [LayoutProfile]
        let optionsSHA256, assetManifestSHA256, upstreamCommit: String
        let originalW23IntentSHA256, aPlanSHA256, catalogSHA256, projectionSHA256: String
        let observation: String
        let entries: [Entry]
    }
    package static let resourceSHA256 = "b51aa6c909e3cf266e6178101f847c0ff461541d2cc36e3db1f75de1bd1fc43f"
    private let wire: Wire
    package var revision: String { wire.revision }
    package var sourceRegistry: RegistryIdentity { wire.sourceRegistry }
    package var entries: [Entry] { wire.entries }

    static func bytes(_ name:String) throws -> Data {
        guard let url=Bundle.module.url(forResource:name,withExtension:"json") else { throw CatalogError.missingResource }
        return try Data(contentsOf:url)
    }
    private static func canonical() throws -> Wire {
        let data=try bytes("fixture-reference-w24-canonical")
        guard NativeEvidenceDigest.bytes(data)==resourceSHA256 else { throw CatalogError.invalid("Changed canonical reference-intent bytes") }
        return try JSONDecoder().decode(Wire.self,from:data)
    }
    private init(wire:Wire) throws {
        let e=JSONEncoder(); e.outputFormatting=[.sortedKeys]
        guard try e.encode(wire)==e.encode(Self.canonical()) else { throw CatalogError.invalid("Noncanonical reference intent") }
        let library=try FixtureLibrary.loadW24Canonical()
        guard wire.sourceRegistry == (try W24Contract.sourceRegistry), wire.sourceProfile==W24Contract.sourceProfile,
              wire.nativeProfiles == [.rhoeTeXW24,.openTypeW24], wire.observation=="notRun",
              wire.optionsSHA256==W23ReferenceContext.optionsDigest,
              wire.assetManifestSHA256==W23ReferenceContext.assetManifestDigest,
              wire.upstreamCommit==W24Contract.katexCommit,
              wire.catalogSHA256==library.identity.catalogSHA256, wire.projectionSHA256==library.identity.projectionSHA256,
              wire.entries.count==235, wire.entries.filter({$0.expected=="accept"}).count==8,
              wire.entries.filter({$0.expected==nil}).count==227 else { throw CatalogError.invalid("Reference intent/library/context mismatch") }
        for (entry,fixture) in zip(wire.entries,library.snapshot.fixtures) {
            guard entry.fixtureID==fixture.id, entry.source.utf8.elementsEqual(fixture.source.utf8),
                  entry.displayMode==fixture.displayMode,
                  entry.sourceUTF8SHA256==NativeEvidenceDigest.bytes(Data(entry.source.utf8)) else { throw CatalogError.invalid("Reference intent original source/mode differs") }
        }
        self.wire=wire
    }
    package static func load() throws -> Self { try Self(wire:canonical()) }
    /// Edits or another source context have no inferred expectation. The caller
    /// still creates a fresh complete request identity and records real outcomes.
    package func entry(fixtureID:String, request:CompileRequest) -> Entry? {
        guard request.registry==wire.sourceRegistry, request.sources.primary.profile==wire.sourceProfile,
              request.sources.definitions.isEmpty,
              let row=wire.entries.first(where:{$0.fixtureID==fixtureID}),
              row.source.utf8.elementsEqual(request.sources.primary.text.utf8),
              row.displayMode==(request.mode == .display) else { return nil }
        return row
    }
    package init(from decoder:any Decoder) throws { try self.init(wire:Wire(from:decoder)) }
    package func encode(to encoder:any Encoder) throws { try wire.encode(to:encoder) }
}
