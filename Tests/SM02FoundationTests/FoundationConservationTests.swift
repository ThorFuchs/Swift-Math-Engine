import Foundation
import Testing
import SwiftMathDigest
import SwiftMathModel
import SwiftMathNotation
import SwiftMathCatalog

@Test func catalogBundleAndFrozenDigestAreConserved() throws {
    let data = try RegistrySnapshot.w24EverydaySourceManifestData()
    let identity = try W24Contract.sourceRegistry
    let expected = identity.digest.hex
    #expect(Digest.hex(Digest.sha256(data)) == expected)
    let registry = try RegistrySnapshot.w24EverydaySource()
    #expect(registry.identity == identity)
    #expect(registry.identity.digest.hex == expected)
    var changed = data
    changed.append(0)
    #expect(Digest.hex(Digest.sha256(changed)) != expected)
}

@Test func admissionCardRejectsChangedBytesAndForeignIdentity() throws {
    let binding = try AdmittedNativeBinding(.e24CompatibilityEveryday)
    let data = try binding.admissionCardData()
    _ = try binding.validateAdmissionCard(data)
    var changed = data
    changed.append(0)
    #expect(throws: (any Error).self) { try binding.validateAdmissionCard(changed) }
    let foreign = try AdmittedNativeBinding(.e24OpenTypeEveryday)
    #expect(throws: (any Error).self) { try binding.validateAdmissionCard(foreign.admissionCardData()) }
}

@Test func notationKeepsExactSourceRevisionAndUTF8Boundaries() throws {
    let source = try SourceDocument(key: .init(documentID: "sm02-source", revision: 1), utf8: Data([0xc3, 0xa9]), profile: .katex019)
    let span = try source.span(0..<2)
    #expect(try source.slice(span).utf8.elementsEqual([0xc3, 0xa9]))
    #expect(throws: ContractError.self) { try source.span(1..<2) }
    let wrong = SourceSpan(source: .init(documentID: "sm02-source", revision: 2), start: 0, end: 2)
    #expect(throws: ContractError.self) { try source.validate(wrong) }
    let request = try CompileRequest(sources: .init(primary: source), registry: RegistrySnapshot.firstSliceIdentity, mode: .inline)
    var builder = NotationBuilder(request: request)
    let origin = NotationOrigin(spans: [span])
    let atom = try builder.append(.atom(text: "é", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
    let document = try builder.finalize(root: atom, compilerRevision: "SM02.1-conservation")
    #expect(document.draft.sources.primary.key == source.key)
}
