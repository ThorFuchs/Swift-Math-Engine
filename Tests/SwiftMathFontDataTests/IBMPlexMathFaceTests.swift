import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

/// IBM Plex Math passes the same pinned contracts as STIX Two Math, with its own
/// font, manifests and font-derived role declarations.
final class IBMPlexMathFaceTests: XCTestCase {
    private func data(_ selection: OpenTypeMathFace.Selection) throws -> (OpenTypeFontData, [UInt8]) {
        let identity = try OpenTypeMathResourceIdentity.selection(selection, face: .ibmPlex)
        let bytes = Array(try OpenTypeMathResources.mathData(.ibmPlex, selection))
        return (try OpenTypeFontData(bytes: bytes, resource: identity.font, mathSHA256: identity.mathSHA256), bytes)
    }

    func testEverySelectionAdmitsThePlexFontAndNoSTIXIdentity() throws {
        for selection in OpenTypeMathFace.Selection.allCases {
            let identity = try OpenTypeMathResourceIdentity.selection(selection, face: .ibmPlex)
            XCTAssertEqual(identity.face, .ibmPlex)
            XCTAssertEqual(identity.font.postScriptName, "IBMPlexMath-Regular")
            XCTAssertEqual(identity.font.glyphCount, 7092)
            XCTAssertNotEqual(identity, try OpenTypeMathResourceIdentity.selection(selection, face: .stixTwo))
            XCTAssertEqual(try OpenTypeMathResourceIdentity.selection(selection, face: .stixTwo).face, .stixTwo)
        }
        XCTAssertEqual(try OpenTypeMathResourceIdentity.selected(for: .openTypeW24, face: .ibmPlex),
                       try .w24(.ibmPlex))
        XCTAssertEqual(try OpenTypeMathResourceIdentity.selected(for: .openTypeMacroSharedV15, face: .ibmPlex),
                       try .w26Dotless(.ibmPlex))
        XCTAssertThrowsError(try OpenTypeMathResourceIdentity.selected(for: .katex019, face: .ibmPlex))
        XCTAssertEqual(try OpenTypeMathResourceIdentity.selected(for: .openTypeW24, face: .stixTwo), try .stixW24())
    }

    func testPlexDecodesWithTheW24AndStructuralInventories() throws {
        let (w24, _) = try data(.w24)
        XCTAssertNoThrow(try OpenTypeW24FontInventory(data: w24))
        let (dotless, _) = try data(.dotless)
        XCTAssertNoThrow(try OpenTypeW25FontInventory(data: dotless, profile: .openTypeW25V5))
    }

    func testPlexAccentRolesAreDotlessOnlyAndFlattenedAccentsStayAbsent() throws {
        let (font, bytes) = try data(.accents)
        let table = try OpenTypeSFNT(bytes: bytes).table("GSUB")
        let roles = try OpenTypeAccentRoleInventory(data: font, gsubTable: table,
                                                   rolesData: OpenTypeMathResources.accentRolesData(.ibmPlex))
        XCTAssertEqual(roles.physicalGlyphs.count, 60)
        let i = try font.glyph(for: 0x69)
        let dotless = try XCTUnwrap(roles.substitute(for: i, role: .aboveAccentDotlessBase))
        XCTAssertNotEqual(i, dotless)
        let hat = try font.glyph(for: 0x302)
        XCTAssertNil(roles.substitute(for: hat, role: .flattenedAboveAccentChosenMark))
        // The STIX role declaration does not fit Plex, nor the Plex one STIX.
        XCTAssertThrowsError(try OpenTypeAccentRoleInventory(data: font, gsubTable: table,
                                                            rolesData: OpenTypeMathResources.w26AccentRolesData()))
    }

    func testPlexHasAllFifteenDecorationRoles() throws {
        let (font, _) = try data(.decorations)
        let roles = try OpenTypeDecorationRoleInventory(data: font, rolesData: OpenTypeMathResources.decorationRolesData(.ibmPlex))
        XCTAssertEqual(roles.constructions.count, 15)
        XCTAssertEqual(roles.physicalGlyphs.count, 117)
        XCTAssertThrowsError(try OpenTypeDecorationRoleInventory(data: font, rolesData: OpenTypeMathResources.w26DecorationRolesData()))
    }

    func testPlexTextFacesArePinned() throws {
        for face in OpenTypeMathFace.ibmPlex.textFaces {
            XCTAssertNoThrow(try OpenTypeMathResources.textData(face), "\(face)")
        }
        XCTAssertEqual(OpenTypeMathFace.ibmPlex.textFaces.filter { $0.family == .roman },
                       [.serifRegular, .serifBold, .serifItalic, .serifBoldItalic])
    }
}
