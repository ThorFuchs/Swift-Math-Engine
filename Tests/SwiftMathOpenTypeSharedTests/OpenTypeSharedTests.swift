import Foundation
import Testing
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathOpenTypeResources

@Test func finiteOpenTypeResourceAndOldResolutionEncodingsStaySeparate() throws {
    let identity = try OpenTypeMathResourceIdentity.stixO1()
    let font = try OpenTypeMathContract.stixFont()
    let closure = try FontClosure(resolution: .openTypeMath(identity), fonts: [font])
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    #expect(try decoder.decode(FontClosure.self, from: encoder.encode(closure)) == closure)
    var object = try #require(JSONSerialization.jsonObject(with: encoder.encode(identity)) as? [String: Any])
    object["mathSHA256"] = String(repeating: "1", count: 64)
    #expect(throws: (any Error).self) { try decoder.decode(OpenTypeMathResourceIdentity.self, from: JSONSerialization.data(withJSONObject: object)) }
    let other = try FontResource(id: FontID(rawValue: "foreign"), binarySHA256: SHA256Digest(String(repeating: "2", count: 64)),
        faceIndex: 0, postScriptName: "Foreign", glyphCount: 2, unitsPerEm: 1000)
    #expect(throws: (any Error).self) { try FontClosure(resolution: .openTypeMath(identity), fonts: [font, other]) }
    #expect(throws: (any Error).self) { try FontClosure(resolution: .openTypeMath(identity), fonts: [other]) }
    let old: ResourceResolution = try .katexCompatibility(commit: EngineContract.katexCommit, inventorySHA256: SHA256Digest(String(repeating: "3", count: 64)))
    let oldObject = try #require(JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any])
    #expect(Set(oldObject.keys) == ["katexCompatibility"])
    #expect(LayoutProfile.openTypeV1.rawValue == "OpenTypeMath.v1")
    #expect(LayoutProfile.openTypeO1 != .openTypeV1)
    let bytes = try OpenTypeMathResources.stixData()
    #expect(bytes.count == 838_652)
    #expect(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() == OpenTypeMathContract.fontSHA256)
}

@Test func designUnitsAndPercentagesScaleOnceFromNominal() throws {
    let nominal = try DrawingPoints(20)
    #expect(try MathPercentage(70).applying(toNominal: nominal).value == 14)
    #expect(try MathPercentage(55).applying(toNominal: nominal).value == 11)
    #expect(try OpenTypeMathContract.points(FontDesignUnits(-58), pointSize: nominal, unitsPerEm: 1000).value == -1.16)
    #expect(throws: (any Error).self) { try MathPercentage(101) }
    #expect(throws: (any Error).self) { try MathPercentage(0).applying(toNominal: nominal) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.points(FontDesignUnits(1), pointSize: nominal, unitsPerEm: 0) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.points(FontDesignUnits(Double.greatestFiniteMagnitude), pointSize: DrawingPoints(40), unitsPerEm: 1000) }
}

