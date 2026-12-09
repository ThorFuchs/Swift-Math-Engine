import Foundation
import Testing
import SwiftMathModel
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

@Test func explicitSTIXStyledFacesShapeAndRejectChangedBytes() throws {
    for face in OpenTypeTextFace.allCases {
        let bytes = try OpenTypeMathResources.stixTextData(face)
        let owner = try OpenTypeStyledTextShaper(data: bytes, face: face, pointSize: 20)
        let shaped = try owner.shape("office AV")
        #expect(shaped.face == (try face.resource()))
        #expect(shaped.text == "office AV")
        #expect(!shaped.glyphs.isEmpty && shaped.width > 0)
        #expect(shaped.glyphs.allSatisfy { $0.id.rawValue != 0 && $0.utf16Index >= 0 && $0.utf16Index < 9 })
        #expect(throws: (any Error).self) { try owner.shape("α") }
        try owner.close()
        #expect(throws: (any Error).self) { try owner.shape("a") }
        var changed = bytes; changed[changed.startIndex] ^= 1
        #expect(throws: (any Error).self) { try OpenTypeStyledTextShaper(data: changed, face: face, pointSize: 20) }
    }
}

@Test func expandedSTIXAccentsUsePhysicalDotlessBases() throws {
    let bytes = try OpenTypeMathResources.stixTextData(.regular)
    let owner = try OpenTypeStyledTextShaper(data: bytes, face: .regular, pointSize: 20)
    defer { try? owner.close() }
    let i = try owner.shapeExpandedAccent(base: 105, command: .acute)
    let j = try owner.shapeExpandedAccent(base: 106, command: .grave)
    #expect(i.text.unicodeScalars.first?.value == 0x0131)
    #expect(j.text.unicodeScalars.first?.value == 0x0237)
    #expect(!i.glyphs.isEmpty && !j.glyphs.isEmpty)
    #expect(throws: (any Error).self) { try owner.shapeAccent(base: 105, command: .acute) }
}
