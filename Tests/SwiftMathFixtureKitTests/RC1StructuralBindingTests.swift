import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit

final class RC1StructuralBindingTests: XCTestCase {
    func testBraceLabelCardAddsOnlyItsOwnExplicitAssociation() throws {
        let binding = try AdmittedNativeBinding(.rc1OpenTypeBraceLabels)
        XCTAssertEqual(binding.profile, .openTypeRC1BraceLabelsV1)
        let card = try binding.admissionCardData()
        let closure = try binding.validateAdmissionCard(card)
        XCTAssertEqual(closure.fonts.first?.binarySHA256.hex,
            "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
        let old = try FixtureLibrary.loadRC1Structural(), current = try FixtureLibrary.loadRC1BraceLabels()
        XCTAssertEqual(old.identity.catalogSHA256, current.identity.catalogSHA256)
        XCTAssertEqual(old.identity.projectionSHA256, current.identity.projectionSHA256)
        XCTAssertNil(old.admission.nativeCards[binding.selection.rawValue])
        XCTAssertThrowsError(try old.validateNativeAssociation(binding))
        try current.validateNativeAssociation(binding)
        for (key, value) in old.admission.nativeCards { XCTAssertEqual(current.admission.nativeCards[key], value) }
        XCTAssertThrowsError(try binding.validateAdmissionCard(Data("foreign card".utf8)))
        let source = SourceDocument(key: .init(documentID: "brace-reference", revision: 1),
            text: #"\underbrace{x}_{n}"#, profile: .katex0191)
        let request = try CompileRequest(sources: .init(primary: source), registry: W24Contract.sourceRegistry, mode: .display)
        let identity = try W23ReferenceRequestIdentity(referenceContext: .current(), request: request,
            token: RequestToken(id: "brace-reference", generation: 1), instanceID: "page", fixtureID: "g08-f08",
            sourceEpoch: 1, nativeProfile: binding.profile, fontSizeCSSPixels: 20, dark: false)
        XCTAssertEqual(identity.nativeProfile, binding.profile)
    }
    func testStructuralCardAndLibraryAreExplicitAdditions() throws {
        let binding = try AdmittedNativeBinding(.rc1OpenTypeStructural)
        XCTAssertEqual(binding.profile, .openTypeW25V5)
        XCTAssertEqual(binding.registry, try W24Contract.sourceRegistry)
        let card = try binding.admissionCardData()
        let closure = try binding.validateAdmissionCard(card)
        XCTAssertEqual(closure.fonts.first?.binarySHA256.hex,
            "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
        XCTAssertThrowsError(try binding.validateAdmissionCard(Data("foreign card".utf8)))
        let old = try FixtureLibrary.loadE25CurrentNative()
        let current = try FixtureLibrary.loadRC1Structural()
        XCTAssertEqual(old.identity.catalogSHA256, current.identity.catalogSHA256)
        XCTAssertEqual(old.identity.projectionSHA256, current.identity.projectionSHA256)
        XCTAssertNil(old.admission.nativeCards[binding.selection.rawValue])
        try current.validateNativeAssociation(binding)
        for (key, value) in old.admission.nativeCards { XCTAssertEqual(current.admission.nativeCards[key], value) }
        XCTAssertThrowsError(try old.validateNativeAssociation(binding))
    }

    func testReferenceIdentityUsesExactStructuralProfileAndSource() throws {
        let source = SourceDocument(key: .init(documentID: "structural-reference", revision: 1),
            text: #"\left\{x\middle|x>0\right\}"#, profile: .katex0191)
        let request = try CompileRequest(sources: .init(primary: source), registry: W24Contract.sourceRegistry, mode: .display)
        let context = try W23ReferenceContext.current(), token = RequestToken(id: "structural-reference", generation: 1)
        let key = try W23ReferenceRequestIdentity(referenceContext: context, request: request, token: token,
            instanceID: "page", fixtureID: "g05-f08", sourceEpoch: 1, nativeProfile: .openTypeW25V5,
            fontSizeCSSPixels: 20, dark: false)
        XCTAssertEqual(key.nativeProfile, .openTypeW25V5)
        XCTAssertThrowsError(try W23ReferenceRequestIdentity(referenceContext: context, request: request, token: token,
            instanceID: "page", fixtureID: "g05-f08", sourceEpoch: 1, nativeProfile: .openTypeW25V4,
            fontSizeCSSPixels: 20, dark: false))
    }
}
