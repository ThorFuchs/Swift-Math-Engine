import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathFixtureKit

final class E25CurrentNativeBindingTests: XCTestCase {
    func testSeparateAssociationConservesFrozen235AndOldCardMap() throws {
        let dataOnly=try FixtureLibrary.loadW24Canonical()
        let current=try FixtureLibrary.loadE25CurrentNative()
        XCTAssertEqual(dataOnly.snapshot.fixtures.count,235)
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        XCTAssertEqual(try encoder.encode(dataOnly.snapshot),try encoder.encode(current.snapshot))
        XCTAssertEqual(try encoder.encode(dataOnly.outline),try encoder.encode(current.outline))
        XCTAssertNotEqual(dataOnly.identity.admissionRevision,current.identity.admissionRevision)
        XCTAssertEqual(current.identity.parent,dataOnly.identity.parent)
        for (key,value) in dataOnly.admission.nativeCards { XCTAssertEqual(current.admission.nativeCards[key],value) }
        XCTAssertEqual(current.admission.nativeCards.count,dataOnly.admission.nativeCards.count+2)
        for selection:AdmittedNativeSelection in [.e24CompatibilityEveryday,.e24OpenTypeEveryday] {
            let binding=try AdmittedNativeBinding(selection)
            XCTAssertNoThrow(try current.validateNativeAssociation(binding))
            XCTAssertThrowsError(try dataOnly.validateNativeAssociation(binding))
            XCTAssertEqual(try binding.registrySnapshot().identity,try W24Contract.sourceRegistry)
            XCTAssertEqual(binding.coreTarget,.presentationW23)
            XCTAssertEqual(binding.requiresSemanticProjection,selection == .e24OpenTypeEveryday)
        }
    }
    func testCurrentBindingAndCardCannotBeRelabelledAsNewStructuralCapability() throws {
        for selection:AdmittedNativeSelection in [.e24CompatibilityEveryday,.e24OpenTypeEveryday] {
            let binding=try AdmittedNativeBinding(selection), data=try InspectionEncoding.encode(binding)
            XCTAssertEqual(try JSONDecoder().decode(AdmittedNativeBinding.self,from:data),binding)
            var object=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
            object["profile"]=LayoutProfile.openTypeW25V5.rawValue
            XCTAssertThrowsError(try JSONDecoder().decode(AdmittedNativeBinding.self,
                from:JSONSerialization.data(withJSONObject:object)))
            var card=try binding.admissionCardData();card.append(10)
            XCTAssertThrowsError(try binding.validateAdmissionCard(card))
            let other=try AdmittedNativeBinding(selection == .e24CompatibilityEveryday
                ? .e24OpenTypeEveryday : .e24CompatibilityEveryday)
            XCTAssertThrowsError(try binding.validateAdmissionCard(other.admissionCardData()))
        }
    }
}
