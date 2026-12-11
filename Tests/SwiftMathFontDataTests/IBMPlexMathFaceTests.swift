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
        XCTAssertEqual(try OpenTypeMathResourceIdentity.selected(for: .openTypeSharedText, face: .ibmPlex),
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

/// OpenTypeMathErrata: corrections bound to one exact font, checked against the
/// shipped records, applied to the typed view only.
final class OpenTypeMathErrataTests: XCTestCase {
    private func data(_ face: OpenTypeMathFace) throws -> OpenTypeFontData {
        let identity = try OpenTypeMathResourceIdentity.selection(.w24, face: face)
        let bytes = Array(try OpenTypeMathResources.mathData(face, .w24))
        return try OpenTypeFontData(bytes: bytes, resource: identity.font, mathSHA256: identity.mathSHA256)
    }

    func testTheConnectorCheckFindsExactlyEachFacesErrata() throws {
        for face in OpenTypeMathFace.allCases {
            let raw = try data(face).rawMath
            let suspected = OpenTypeMathErrata.suspectedSwappedExtenders(raw).map { "\($0.0)/\($0.1)" }
            let listed = (OpenTypeMathErrata.of(face)?.extenderFlags ?? []).map { "\($0.direction)/\($0.baseGlyph)" }
            XCTAssertEqual(Set(suspected), Set(listed), "\(face)")
            XCTAssertEqual(suspected.count, listed.count, "\(face)")
        }
        XCTAssertNil(OpenTypeMathErrata.of(.stixTwo))
        XCTAssertEqual(OpenTypeMathErrata.of(.ibmPlex)?.extenderFlags.count, 6)
    }

    func testPlexUpArrowRepeatsItsStemNotItsHead() throws {
        let plex = try data(.ibmPlex)
        XCTAssertEqual(plex.errataRevision, "E.IBMPlexMath.errata.v1")
        for scalar: UInt32 in [0x2191, 0x21D1, 0x2308, 0x2309, 0x27F0, 0x290A] {
            let glyph = try plex.glyph(for: scalar)
            let corrected = try XCTUnwrap(plex.construction(of: glyph, direction: .vertical))
            let raw = try XCTUnwrap(plex.rawConstruction(of: glyph, direction: .vertical))
            XCTAssertEqual(corrected.assembly?.parts.map(\.isExtender), [true, false], String(scalar, radix: 16))
            XCTAssertEqual(raw.assembly?.parts.map(\.isExtender), [false, true], String(scalar, radix: 16))
            XCTAssertEqual(corrected.key.errataRevision, "E.IBMPlexMath.errata.v1")
            XCTAssertNil(raw.key.errataRevision)
            XCTAssertNotEqual(corrected.key, raw.key)
        }
        // An assembly the errata do not name is the font's own, with no errata identity.
        let down = try XCTUnwrap(plex.construction(of: plex.glyph(for: 0x2193), direction: .vertical))
        XCTAssertEqual(down.assembly?.parts.map(\.isExtender), [false, true])
        XCTAssertNil(down.key.errataRevision)
        XCTAssertNil(try data(.stixTwo).errataRevision)
    }

    func testAnErratumThatMeetsAnotherRecordRefusesTheFont() throws {
        let plex = try data(.ibmPlex)
        let errata = try XCTUnwrap(OpenTypeMathErrata.of(.ibmPlex))
        func check(_ entries: [OpenTypeMathErrata.ExtenderFlags], font: String? = nil) throws {
            let changed = OpenTypeMathErrata(revision: errata.revision, fontSHA256: font ?? errata.fontSHA256,
                                             mathSHA256: errata.mathSHA256, extenderFlags: entries)
            _ = try OpenTypeFontData.corrections(changed, resource: plex.resource, mathSHA256: plex.mathSHA256, raw: plex.rawMath)
        }
        XCTAssertNoThrow(try check(errata.extenderFlags))
        let first = errata.extenderFlags[0]
        var original = first.original
        original[1] = .init(glyph: original[1].glyph, startConnector: original[1].startConnector + 1,
                            endConnector: original[1].endConnector, fullAdvance: original[1].fullAdvance, flags: original[1].flags)
        let moved = OpenTypeMathErrata.ExtenderFlags(direction: first.direction, baseGlyph: first.baseGlyph, original: original,
                                                     extenders: first.extenders, reason: first.reason)
        XCTAssertThrowsError(try check([moved]))
        let elsewhere = OpenTypeMathErrata.ExtenderFlags(direction: .horizontal, baseGlyph: first.baseGlyph, original: first.original,
                                                         extenders: first.extenders, reason: first.reason)
        XCTAssertThrowsError(try check([elsewhere]))
        XCTAssertThrowsError(try check([first, first]))
        XCTAssertThrowsError(try check(errata.extenderFlags, font: String(repeating: "0", count: 64)))
    }
}
