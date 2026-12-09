import Testing
import SwiftMathModel
import SwiftMathNativeContracts
import SwiftMathContractFixtures

@Test func nativeReceiptRejectsSubstitutionAndSizeChanges() throws {
    let font = try ContractFixtures.drawingResources().fonts[0]
    let size = try DrawingPoints(20)
    let receipt = try FontUseReceipt(requested: font, actual: font, requestedSize: size,
                                     actualSize: size, providerRevision: "contract-test-only")
    #expect(receipt.resource == font)
    #expect(throws: ContractError.self) {
        try FontUseReceipt(requested: font, actual: font, requestedSize: size,
                           actualSize: DrawingPoints(21), providerRevision: "contract-test-only")
    }
    let different = try FontResource(id: font.id, binarySHA256: SHA256Digest(String(repeating: "0", count: 64)),
        faceIndex: font.faceIndex, postScriptName: font.postScriptName, glyphCount: font.glyphCount, unitsPerEm: font.unitsPerEm)
    #expect(throws: ContractError.self) {
        try FontUseReceipt(requested: font, actual: different, requestedSize: size,
                           actualSize: size, providerRevision: "contract-test-only")
    }
}
