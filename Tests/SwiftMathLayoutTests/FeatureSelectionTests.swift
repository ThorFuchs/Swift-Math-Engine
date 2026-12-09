import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData

final class FeatureSelectionTests: XCTestCase {
    func testDotlessContextRequiresItsExactReleasedRegistryAndConservesPhysicalPreparation() throws {
        let old = try RegistrySnapshot.featuresPrimary(), next = try RegistrySnapshot.featuresPrimaryDotless()
        let context = KaTeXPreparationContext.featuresPrimaryDotless
        XCTAssertEqual(context.rawValue,"W16.C.features-primary-dotless.v1")
        XCTAssertEqual(context.notationSchemaVersion,8)
        XCTAssertEqual(context.layoutProfile,.rhoeTeXFeaturesV1)
        try context.validateFeatureSelection(next.featureSelection(),registry:next.identity)
        XCTAssertThrowsError(try context.validateFeatureSelection(old.featureSelection(),registry:old.identity))
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresPrimary.validateFeatureSelection(next.featureSelection(),registry:next.identity))
        XCTAssertThrowsError(try context.validateFeatureSelection(nil,registry:next.identity))
        XCTAssertThrowsError(try context.validateFeatureSelection(.init(registry:next.identity,tier:.stretch),registry:next.identity))
        let oldFont = try old.fontStyleSelection(), newFont = try next.fontStyleSelection()
        let oldOps = try old.operatorDelimiterSelection(), newOps = try next.operatorDelimiterSelection()
        let oldFaces = KaTeXMetrics.preparationFaces(context:.featuresPrimary,selection:oldFont,operatorSelection:oldOps)
        let newFaces = KaTeXMetrics.preparationFaces(context:context,selection:newFont,operatorSelection:newOps)
        XCTAssertEqual(newFaces,oldFaces); XCTAssertEqual(newFaces.count,19)
        var count = 0
        for face in newFaces {
            let scalars = KaTeXMetrics.preparationScalars(face:face,context:context,selection:newFont,operatorSelection:newOps)
            XCTAssertEqual(scalars,KaTeXMetrics.preparationScalars(face:face,context:.featuresPrimary,selection:oldFont,operatorSelection:oldOps))
            count += scalars.count
            if face == .mathItalic { XCTAssertTrue(scalars.contains(0xe131)); XCTAssertTrue(scalars.contains(0xe237)) }
        }
        XCTAssertEqual(count,1640)
    }
    func testExactFeatureSelectionDoesNotExpandOldContexts() throws {
        let r = try RegistrySnapshot.featuresPrimary(), f = try r.featureSelection()
        try KaTeXPreparationContext.featuresPrimary.validateFeatureSelection(f,registry:r.identity)
        XCTAssertEqual(KaTeXPreparationContext.featuresPrimary.notationSchemaVersion,8)
        XCTAssertEqual(KaTeXPreparationContext.featuresPrimary.layoutProfile,.rhoeTeXFeaturesV1)
        XCTAssertThrowsError(try KaTeXPreparationContext.authoringStretch.validateFeatureSelection(f,registry:r.identity))
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresPrimary.validateFeatureSelection(nil,registry:r.identity))
        let stretch = try RegistrySnapshot.featuresStretch()
        XCTAssertThrowsError(try KaTeXPreparationContext.featuresPrimary.validateFeatureSelection(stretch.featureSelection(),registry:stretch.identity))
        for context in KaTeXPreparationContext.allCases where !context.usesFeatureContract {
            try context.validateFeatureSelection(nil,registry:nil)
        }
        let source = try RegistrySnapshot.authoringStretch()
        let faces = try KaTeXMetrics.preparationFaces(context:.authoringStretch,selection:source.fontStyleSelection(),operatorSelection:source.operatorDelimiterSelection())
        let total = try faces.reduce(0) { $0 + KaTeXMetrics.preparationScalars(face:$1,context:.authoringStretch,selection:try source.fontStyleSelection(),operatorSelection:try source.operatorDelimiterSelection()).count }
        XCTAssertEqual(faces.count,19); XCTAssertEqual(total,1585)
    }
}
