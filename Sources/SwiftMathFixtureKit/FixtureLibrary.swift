import Foundation
import SwiftMathModel

/// An additive, explicitly admitted catalogue. The historical schema-1 loader
/// and schema-2 report remain independent and unchanged.
package struct FixtureLibrarySnapshot: Codable, Sendable {
    package let schemaVersion: Int
    package let catalogVersion: String
    package let reference: ReferencePin
    package let fixtures: [Fixture]
}

package struct FixtureOutline: Codable, Sendable {
    package struct Group: Codable, Sendable, Identifiable {
        package let id: String
        package let title: String
        package let subtitle: String
        package let gate: String
        package let fixtureIDs: [String]
    }
    package struct Collection: Codable, Sendable, Identifiable {
        package let id: String
        package let title: String
        package let groups: [Group]
    }
    package let schemaVersion: Int
    package let projectionVersion: String
    package let catalogVersion: String
    package let collections: [Collection]
}

/// E-owned release descriptor; hashes cover the original resource bytes, not a
/// re-encoding. An engine card remains an engine admission, not evidence that
/// newly curated inputs were executed.
package struct FixtureLibraryAdmission: Codable, Sendable {
    package let revision: String
    package let catalogVersion: String
    package let catalogSHA256: String
    package let projectionVersion: String
    package let projectionSHA256: String
    package let baselineCatalogVersion: String
    package let baselineCatalogSHA256: String
    package let implementationSHA: String
    package let operationCheckpointSHA: String
    package let nativeCards: [String: String]
    package let parent: FixtureLibraryParent?
}

/// Flat identity of the immutable library conserved by a new additive version.
/// This does not recursively embed libraries or infer native capabilities.
package struct FixtureLibraryParent: Codable, Equatable, Sendable {
    package let catalogVersion: String
    package let catalogSHA256: String
    package let projectionVersion: String
    package let projectionSHA256: String
    package init(_ identity: FixtureLibraryIdentity) {
        catalogVersion = identity.catalogVersion; catalogSHA256 = identity.catalogSHA256
        projectionVersion = identity.projectionVersion; projectionSHA256 = identity.projectionSHA256
    }
}

package struct FixtureLibraryIdentity: Codable, Equatable, Sendable {
    package let admissionRevision: String
    package let catalogVersion: String
    package let catalogSHA256: String
    package let projectionVersion: String
    package let projectionSHA256: String
    package let baselineCatalogVersion: String
    package let baselineCatalogSHA256: String
    package let parent: FixtureLibraryParent?
}

package struct FixtureLibrary: Sendable {
    package let snapshot: FixtureLibrarySnapshot
    package let outline: FixtureOutline
    package let admission: FixtureLibraryAdmission
    package let identity: FixtureLibraryIdentity

    /// No implicit default or fallback to an unreviewed resource. The bundled
    /// entry is unavailable until E actually releases the admission descriptor.
    package static func loadReview() throws -> Self {
        func bytes(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
                throw CatalogError.missingResource
            }
            return try Data(contentsOf: url)
        }
        return try Self(snapshotData: bytes("fixtures-w15"), outlineData: bytes("fixture-outline-w15"),
                        admissionData: bytes("fixture-library-admission"))
    }

    /// Explicit additive feature library. Its descriptor does not imply that
    /// every row has run in the selected context; qualification is separately scoped.
    package static func loadFeatures() throws -> Self {
        func bytes(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
                throw CatalogError.missingResource
            }
            return try Data(contentsOf: url)
        }
        return try Self(snapshotData: bytes("fixtures-w17-features"), outlineData: bytes("fixture-outline-w17-features"),
                        admissionData: bytes("fixture-library-features-admission"), preserving: loadReview())
    }

    /// Additive reviewed data only. Per-row execution/admission stays separate;
    /// new schema4 reports bind AdmittedNativeBinding rather than legacy fields.
    package static func loadE18Profiles() throws -> Self {
        func bytes(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource:name,withExtension:"json") else { throw CatalogError.missingResource }
            return try Data(contentsOf:url)
        }
        return try Self(snapshotData:bytes("fixtures-w19-e18-profiles"),outlineData:bytes("fixture-outline-w19-e18-profiles"),
            admissionData:bytes("fixture-library-e18-profiles-admission"),preserving:loadFeatures())
    }

    /// The same frozen 227 objects/outline with an explicit additional O3 card
    /// association. This authorizes that profile's attempt, not row success.
    /// The historical loader and descriptor keep their original card map.
    package static func loadE19OpenTypeProfiles() throws -> Self {
        func bytes(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
                throw CatalogError.missingResource
            }
            return try Data(contentsOf: url)
        }
        let library = try Self(snapshotData: bytes("fixtures-w19-e18-profiles"),
            outlineData: bytes("fixture-outline-w19-e18-profiles"),
            admissionData: bytes("fixture-library-e19-opentype-profiles-admission"), preserving: loadFeatures())
        try library.validateNativeAssociation(AdmittedNativeBinding(.e19OpenTypeDelimiters))
        return library
    }

    /// Exact association only; source acceptance, native availability and
    /// comparison are still independent observations for each current request.
    package func validateNativeAssociation(_ binding: AdmittedNativeBinding) throws {
        guard admission.nativeCards[binding.selection.rawValue] == binding.cardSHA256.hex else {
            throw CatalogError.invalid("Library and canonical native profile card differ")
        }
    }

    /// Same frozen objects/outline, with a separately versioned F association.
    /// Loading it authorizes an explicit attempt, never an individual row pass.
    package static func loadE21FractionProfiles() throws -> Self {
        func bytes(_ name: String) throws -> Data {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
                throw CatalogError.missingResource
            }
            return try Data(contentsOf: url)
        }
        let library = try Self(snapshotData: bytes("fixtures-w19-e18-profiles"),
            outlineData: bytes("fixture-outline-w19-e18-profiles"),
            admissionData: bytes("fixture-library-e21-fraction-profiles-admission"), preserving: loadFeatures())
        try library.validateNativeAssociation(AdmittedNativeBinding(.e21CompatibilityFractions))
        return library
    }

    /// A child release must explicitly provide its validated immutable parent.
    /// Historical admission descriptors have no parent and keep their original behavior.
    package init(snapshotData: Data, outlineData: Data, admissionData: Data,
                preserving parentLibrary: FixtureLibrary? = nil) throws {
        let decoder = JSONDecoder()
        let snapshot = try decoder.decode(FixtureLibrarySnapshot.self, from: snapshotData)
        let outline = try decoder.decode(FixtureOutline.self, from: outlineData)
        let admission = try decoder.decode(FixtureLibraryAdmission.self, from: admissionData)
        guard (admission.parent == nil) == (parentLibrary == nil) else {
            throw CatalogError.invalid("Missing or unexpected parent library conservation input")
        }
        if let parentLibrary {
            guard admission.parent == FixtureLibraryParent(parentLibrary.identity),
                  snapshot.catalogVersion != parentLibrary.snapshot.catalogVersion else {
                throw CatalogError.invalid("Child library differs from its declared immutable parent identity")
            }
            let encode = JSONEncoder(); encode.outputFormatting = [.sortedKeys]
            var groups: [String: FixtureOutline.Group] = [:]
            for group in outline.collections.flatMap(\.groups) {
                guard groups.updateValue(group, forKey: group.id) == nil else {
                    throw CatalogError.invalid("Duplicate child outline group")
                }
            }
            for group in parentLibrary.groups {
                guard let child = groups[group.id], try encode.encode(group) == encode.encode(child) else {
                    throw CatalogError.invalid("Historical outline group changed: \(group.id)")
                }
            }
        }
        let baseline = try FixtureCatalog.load()
        let oldAdmission = try FixtureCatalogAdmission.current()
        try oldAdmission.validate(baseline)
        func digest(_ text: String, _ count: Int) -> Bool {
            text.utf8.count == count && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
                && text != String(repeating: "0", count: count)
        }
        guard snapshot.schemaVersion == 2, outline.schemaVersion == 1,
              !admission.revision.isEmpty, !snapshot.catalogVersion.isEmpty,
              snapshot.catalogVersion != baseline.catalogVersion,
              snapshot.catalogVersion == admission.catalogVersion,
              outline.catalogVersion == snapshot.catalogVersion,
              !outline.projectionVersion.isEmpty, outline.projectionVersion == admission.projectionVersion,
              NativeEvidenceDigest.bytes(snapshotData) == admission.catalogSHA256,
              NativeEvidenceDigest.bytes(outlineData) == admission.projectionSHA256,
              admission.baselineCatalogVersion == baseline.catalogVersion,
              admission.baselineCatalogSHA256 == oldAdmission.catalogSHA256,
              snapshot.reference.version == baseline.reference.version,
              snapshot.reference.commit == baseline.reference.commit,
              snapshot.reference.sourceProfile == baseline.reference.sourceProfile,
              digest(admission.implementationSHA, 40), digest(admission.operationCheckpointSHA, 40),
              !admission.nativeCards.isEmpty,
              admission.nativeCards.allSatisfy({ !$0.key.isEmpty && digest($0.value, 64) }) else {
            throw CatalogError.invalid("Unreviewed library resource/pin/runtime identity")
        }
        var byID: [String: Fixture] = [:]
        let baselineFixtures = parentLibrary?.snapshot.fixtures ?? baseline.groups.flatMap(\.fixtures)
        let baselineIDs = Set(baselineFixtures.map(\.id))
        func sourceKey(_ fixture: Fixture) -> String {
            NativeEvidenceDigest.bytes(Data(fixture.source.utf8)) + (fixture.displayMode ? ":display" : ":inline")
        }
        // Historical deliberate duplicates remain unchanged. New rows reuse an
        // existing identity when the exact UTF-8 source and mode already exist.
        var sourceKeys = Set(baselineFixtures.map(sourceKey))
        for fixture in snapshot.fixtures {
            guard !fixture.id.isEmpty, !fixture.source.isEmpty, byID.updateValue(fixture, forKey: fixture.id) == nil else {
                throw CatalogError.invalid("Duplicate or empty library fixture")
            }
            if !baselineIDs.contains(fixture.id), !sourceKeys.insert(sourceKey(fixture)).inserted {
                throw CatalogError.invalid("New fixture duplicates an existing source/mode; reuse its ID")
            }
        }
        // Compare every field, preserving Unicode source byte distinctions that
        // Swift String equality intentionally treats as canonically equivalent.
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        for fixture in baselineFixtures {
            guard let next = byID[fixture.id], try encoder.encode(fixture) == encoder.encode(next) else {
                throw CatalogError.invalid("Historical fixture object changed: \(fixture.id)")
            }
        }
        var collections = Set<String>(), groups = Set<String>(), reachable = Set<String>()
        guard !outline.collections.isEmpty else { throw CatalogError.invalid("Empty outline") }
        for collection in outline.collections {
            guard !collection.id.isEmpty, collections.insert(collection.id).inserted,
                  !collection.title.isEmpty, !collection.groups.isEmpty else {
                throw CatalogError.invalid("Duplicate or empty collection")
            }
            for group in collection.groups {
                guard !group.id.isEmpty, groups.insert(group.id).inserted, !group.title.isEmpty,
                      (1...10).contains(group.fixtureIDs.count),
                      Set(group.fixtureIDs).count == group.fixtureIDs.count,
                      group.fixtureIDs.allSatisfy({ byID[$0] != nil }) else {
                    throw CatalogError.invalid("Invalid outline membership: \(group.id)")
                }
                reachable.formUnion(group.fixtureIDs)
            }
        }
        guard reachable == Set(byID.keys) else { throw CatalogError.invalid("Unreachable library fixture") }
        self.snapshot = snapshot; self.outline = outline; self.admission = admission
        identity = FixtureLibraryIdentity(admissionRevision: admission.revision,
            catalogVersion: admission.catalogVersion, catalogSHA256: admission.catalogSHA256,
            projectionVersion: admission.projectionVersion, projectionSHA256: admission.projectionSHA256,
            baselineCatalogVersion: admission.baselineCatalogVersion, baselineCatalogSHA256: admission.baselineCatalogSHA256,
            parent: admission.parent)
    }

    package var groups: [FixtureOutline.Group] { outline.collections.flatMap(\.groups) }
    package func group(id: String) throws -> FixtureGroup {
        guard let group = groups.first(where: { $0.id == id }) else { throw CatalogError.invalid("Unknown outline group") }
        let fixtures = Dictionary(uniqueKeysWithValues: snapshot.fixtures.map { ($0.id, $0) })
        return FixtureGroup(id: group.id, title: group.title, subtitle: group.subtitle, gate: group.gate,
                            fixtures: group.fixtureIDs.map { fixtures[$0]! })
    }
    /// Selection is version-scoped; a removed or differently scoped group has a
    /// deterministic first-group fallback. It never changes fixture identity.
    package func restoredGroupID(_ preferred: String?, catalogVersion: String?, projectionVersion: String?) -> String {
        if catalogVersion == identity.catalogVersion, projectionVersion == identity.projectionVersion,
           let preferred, groups.contains(where: { $0.id == preferred }) { return preferred }
        return groups[0].id
    }
    package func membershipSHA256(groupID: String) throws -> String {
        struct Member: Encodable { let fixtureID: String; let sourceUTF8SHA256: String; let displayMode: Bool }
        return try NativeEvidenceDigest.value(group(id: groupID).fixtures.map {
            Member(fixtureID: $0.id, sourceUTF8SHA256: NativeEvidenceDigest.bytes(Data($0.source.utf8)), displayMode: $0.displayMode)
        })
    }
}

/// A new consumer envelope. It cannot be decoded or validated as a historical
/// schema-2 report, and retains the original public request/result types.
package struct FixtureLibraryNativeReport: Codable, Sendable {
    package let schemaVersion: Int
    package let evidenceKind: String
    package let library: FixtureLibraryIdentity
    package let groupID: String
    package let membershipSHA256: String
    package let runtimeContext: String
    package let nativeCardSHA256: String
    package let implementationSHA: String
    package let operationCheckpointSHA: String
    package let host: String
    package let createdAt: String
    package let complete: Bool
    package let comparison: ComparisonState
    package let observations: [NativeFixtureObservation]

    package init(library: FixtureLibrary, groupID: String, runtimeContext: String,
                nativeCardData: Data, observations: [NativeFixtureObservation]) throws {
        schemaVersion = 3; evidenceKind = "lab-versioned-native-stages"; self.library = library.identity
        self.groupID = groupID; membershipSHA256 = try library.membershipSHA256(groupID: groupID)
        self.runtimeContext = runtimeContext; nativeCardSHA256 = NativeEvidenceDigest.bytes(nativeCardData)
        implementationSHA = library.admission.implementationSHA
        operationCheckpointSHA = library.admission.operationCheckpointSHA
        host = ProcessInfo.processInfo.operatingSystemVersionString
        createdAt = ISO8601DateFormatter().string(from: Date()); complete = true; comparison = .notRun
        self.observations = observations
        try validate(library: library, nativeCardData: nativeCardData)
    }

    package func validate(library: FixtureLibrary, nativeCardData: Data) throws {
        struct Card: Decodable {
            let implementationSHA: String
            let operationCheckpointSHA: String
            let catalogSHA256: String
            let registry: RegistryIdentity
            let budgets: EngineBudgets
            let layoutProfile: LayoutProfile
            let compilerProducer: String
            let providerProducer: String
            let layoutProducer: String
            let rendererRevision: String
            let resources: FontClosure
        }
        let card = try JSONDecoder().decode(Card.self, from: nativeCardData)
        if runtimeContext == FeatureConsumerRuntimeCard.context {
            _ = try FeatureConsumerRuntimeCard.validate(nativeCardData)
        }
        let group = try library.group(id: groupID)
        guard schemaVersion == 3, evidenceKind == "lab-versioned-native-stages", self.library == library.identity,
              membershipSHA256 == (try library.membershipSHA256(groupID: groupID)),
              library.admission.nativeCards[runtimeContext] == nativeCardSHA256,
              NativeEvidenceDigest.bytes(nativeCardData) == nativeCardSHA256,
              card.catalogSHA256 == library.identity.baselineCatalogSHA256,
              card.implementationSHA == implementationSHA, card.operationCheckpointSHA == operationCheckpointSHA,
              implementationSHA == library.admission.implementationSHA,
              operationCheckpointSHA == library.admission.operationCheckpointSHA,
              !host.isEmpty, ISO8601DateFormatter().date(from: createdAt) != nil, complete, comparison == .notRun,
              observations.map(\.fixtureID) == group.fixtures.map(\.id) else {
            throw CatalogError.invalid("Versioned report membership/runtime/envelope mismatch")
        }
        for row in observations {
            try row.validate()
            guard row.currentRequest.sources.primary.key.documentID == row.fixtureID,
                  row.currentRequest.sources.primary.profile == .katex019,
                  row.currentRequest.sources.definitions.isEmpty,
                  (try NativeEvidenceDigest.value(row.currentRequest)) == (try NativeEvidenceDigest.value(row.execution.request)),
                  row.currentRequest.registry == card.registry, row.currentRequest.budgets == card.budgets,
                  row.reference.state != .pending,
                  row.reference.state != .accepted || (row.reference.fontsReady && row.reference.version == library.snapshot.reference.version) else {
                throw CatalogError.invalid("Versioned report has incomplete or foreign row")
            }
            if case .completed(.compiled(let document)) = row.execution.compilation {
                guard document.draft.producer == .compatibilityCompiler(revision: card.compilerProducer),
                      (try NativeEvidenceDigest.value(document.draft.sources)) == (try NativeEvidenceDigest.value(row.currentRequest.sources)) else {
                    throw CatalogError.invalid("Versioned report compiler differs from card")
                }
            }
            if case .prepared(let receipt) = row.execution.preparation {
                guard receipt.request.profile == card.layoutProfile, receipt.request.resources == card.resources,
                      receipt.providerRevision == card.providerProducer else {
                    throw CatalogError.invalid("Versioned report preparation differs from card")
                }
            }
            if case .laidOut(let result) = row.execution.layout {
                guard result.displayList.producer == .layoutEngine(revision: card.layoutProducer) else {
                    throw CatalogError.invalid("Versioned report layout differs from card")
                }
            }
            if case .drawn(let artifact) = row.execution.drawing {
                guard artifact.rendererRevision == card.rendererRevision else {
                    throw CatalogError.invalid("Versioned report renderer differs from card")
                }
            }
        }
    }
}
