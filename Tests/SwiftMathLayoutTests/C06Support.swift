import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

enum C06Support {
    struct Expected: Codable {
        let input, text, group, face, kind: String
        let scalar: UInt32
        let variant: MathVariant
        let tuple: [Double]
        let glyph: UInt16
        let fontSHA256: String
        let hmtxAdvanceEm: Double
        let outlineInkXYWHEm: [Double]
        let fontHeaderBoundsXYWHEm: [Double]
    }
    struct Extent: Decodable {
        let input: String
        let displayMode: Bool
        let heightEm, depthEm: Double
    }
    struct Reference: Decodable {
        let sourcePin, A05ProvenanceSHA256, fontInventorySHA256: String
        let records: [Expected]
        let atomExtents: [Extent]
        let compositions: [Composition]
    }
    struct Composition: Decodable {
        let id, source: String
        let displayMode: Bool
        let heightEm, depthEm: Double
    }
    static func reference() throws -> Reference {
        let data = try Data(contentsOf: C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C06/Reference/expectations.json"))
        let value = try JSONDecoder().decode(Reference.self, from: data)
        guard value.sourcePin == EngineContract.katexCommit, value.records.count == 123,
              value.A05ProvenanceSHA256 == "dc5b1c5f5500535bdcb49264ee3be79bef1c6d8bc87652a9dae6bb07e796e498",
              value.fontInventorySHA256 == "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc" else {
            throw ContractError.invalid("Independent C06 expectations changed scope/pin")
        }
        return value
    }
    /// The pinned identity of each frozen Greek context; the registries
    /// themselves were retired with ADR 0001 step 4.
    static func identity(_ context: KaTeXPreparationContext) throws -> RegistryIdentity {
        switch context {
        case .legacy: try RegistrySnapshot.ordinaryASCIIIdentity
        case .greek95: try RegistrySnapshot.greek95Identity
        case .greek98: try RegistrySnapshot.greek98Identity
        case .greek123: try RegistrySnapshot.greek123Identity
        default: throw ContractError.invalid("C06 controls require their frozen Greek context")
        }
    }
    static func entries(_ reference: Reference, context: KaTeXPreparationContext) -> [Expected] {
        reference.records.filter { entry in
            switch context {
            case .legacy: false
            case .greek95: entry.group == "G1" || entry.group == "G2"
            case .greek98: ["G1", "G2", "G3"].contains(entry.group)
            case .greek123: true
            case .symbolsMain, .symbolsAMS, .symbolsAll, .fontStyles, .operatorsAndDelimiters, .operatorsAndDelimitersV2, .operatorsAndDelimitersV3, .tablesPrimary, .tablesStretch, .authoringPrimary, .authoringStretch, .featuresPrimary, .featuresPrimaryDotless, .featuresStretchDotless, .featuresDisplayDotless, .featuresStretchDotlessV2, .featuresDisplayDotlessV2, .featuresConvergenceDotless, .featuresEmptyFractions, .w23CommonSource, .w23RawDataLiteral, .w24EverydaySource: false
            }
        }
    }
    /// Direct notation diagnostic only. This is never a B compilation result.
    static func manual(_ expected: Expected, context: KaTeXPreparationContext, mode: MathMode,
                       id: UInt32 = 907, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C06.manual." + expected.group + "." + String(id), revision: 1),
            text: expected.input, profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let node = NotationNode(id: .init(rawValue: id), kind: .atom(text: expected.text, role: .identifier,
            atomClass: .ordinary, variant: expected.variant), origin: origin,
            compatibilityFace: try XCTUnwrap(KaTeXAtomFace(rawValue: expected.face)))
        return try .init(.init(sources: .init(primary: source), registry: identity(context), mode: mode,
            producer: .manualContractFixture(id: "C06.explicit-Greek-direct-notation"), root: node.id, nodes: [node]), budgets: budgets)
    }
    static func write<T: Encodable>(_ value: T, name: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C06_EVIDENCE_DIR"] else { return }
        let dir = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try InspectionEncoding.encode(value).write(to: dir.appendingPathComponent(name))
    }
}
