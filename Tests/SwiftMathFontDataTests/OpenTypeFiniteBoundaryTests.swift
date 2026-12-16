import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources
import SwiftMathFontData

@Test func openTypeProductionDataAPIRecordsBelowEqualityAboveAndAbsentPresentZeroAtSixSizes() throws {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    let v = GlyphID(rawValue:3321), a = GlyphID(rawValue:3300)
    var records: [[String:Any]] = []
    // Independent retained STIX intervals, not values recomputed from C's table lookup.
    for sizeValue in [20.0,14,11,40,28,22] {
        let size = try DrawingPoints(sizeValue)
        for (boundary,height,interval,expected) in [
            (156.0,156.0.nextDown,0,-222.0),(156,156,1,-118),(156,156.0.nextUp,1,-118),
            (280,280.0.nextDown,1,-118),(280,280,2,202),(280,280.0.nextUp,2,202)] {
            let units = try FontDesignUnits(height)
            let lookup = try data.kern(of:v,corner:.bottomRight,at:units)
            let result = try #require(lookup)
            #expect(result.value == expected)
            let points = try data.points(result,at:size).value
            #expect(abs(points - expected * sizeValue / 1000) < 1e-12)
            records.append(["glyph":v.rawValue,"corner":"BottomRight","boundaryDU":boundary,"queryDU":height,
                "queryPt":try data.points(units,at:size).value,"sizePt":sizeValue,"interval":interval,
                "actualDU":result.value,"actualPt":points,"kind":"present"])
        }
        #expect(try data.kern(of:a,corner:.topLeft,at:.zero) == nil)
        let zeroLookup = try data.kern(of:a,corner:.bottomRight,at:.zero)
        let zero = try #require(zeroLookup)
        #expect(zero.value == 0)
        records.append(["glyph":a.rawValue,"corner":"TopLeft","queryDU":0,"queryPt":0,"sizePt":sizeValue,"interval":"absent","kind":"absent"])
        records.append(["glyph":a.rawValue,"corner":"BottomRight","queryDU":0,"queryPt":0,"sizePt":sizeValue,"interval":0,"kind":"present","actualDU":zero.value,"actualPt":0])
    }
    #expect(records.count == 48)
    if let folder = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/opentype-boundary" }) {
        let url = URL(fileURLWithPath:folder,isDirectory:true)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        let payload: [String:Any] = ["kind":"Actual production data API calls; no source/native renderer inference",
            "testedSource":ProcessInfo.processInfo.environment["SWIFT_MATH_TESTED_SOURCE"] ?? "notSupplied",
            "fontSHA256":identity.font.binarySHA256.hex,"mathSHA256":identity.mathSHA256.hex,
            "decoder":data.decoderRevision,"rawDecoder":data.rawDecoderRevision,"devicePolicy":data.devicePolicy,
            "unitsPerEm":identity.font.unitsPerEm,"lookupPolicy":"Equality selects next interval; absent differs from present zero","queries":records]
        try JSONSerialization.data(withJSONObject:payload,options:[.sortedKeys,.prettyPrinted])
            .write(to:url.appendingPathComponent("production-kern-boundaries.json"),options:.atomic)
    }
}

@Test func openTypeFractionLengthFieldsMatchRetainedRawSTIXWithoutPercentageConfusion() throws {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    let expected: [(OpenTypeFontData.LengthField,Double)] = [(.axisHeight,258),(.fractionRuleThickness,68),
        (.fractionNumeratorShiftUp,585),(.fractionNumeratorDisplayStyleShiftUp,640),
        (.fractionDenominatorShiftDown,585),(.fractionDenominatorDisplayStyleShiftDown,640),
        (.fractionNumeratorGapMin,68),(.fractionNumDisplayStyleGapMin,150),
        (.fractionDenominatorGapMin,68),(.fractionDenomDisplayStyleGapMin,150)]
    for (field,value) in expected { #expect(try data.length(field).value == value) }
    #expect(try data.percentage(.script).value == 70)
    #expect(try data.percentage(.scriptScript).value == 55)
}
