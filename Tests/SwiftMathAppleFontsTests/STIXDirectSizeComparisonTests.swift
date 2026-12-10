import Foundation
import Testing
import SwiftMathModel
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

/// Functional shaping observations, not benchmark or optical approval. The
/// direct-size and affine results remain separate in the saved evidence.
@Test func stixDirectSizeShapingComparisonRecordsActualObservations() throws {
    let math = try OpenTypeFontProvider(data: OpenTypeMathResources.stixW24Data(), identity: .stixW24(), profile: .openTypeW24)
    defer { try? math.close() }
    let nominal = try DrawingPoints(20)
    let sizes = try [MathStyle.text, .script, .scriptScript].map { try math.metrics.size(for: $0, nominal: nominal).value }
    let samples = ["office", "iiii", "a a", "éüα", "AV"]
    var rows: [[String: Any]] = []
    func entries(_ run: OpenTypeStyledTextShaper.Run) -> [[String: Any]] {
        run.glyphs.map { ["glyph": Int($0.id.rawValue), "utf16Index": $0.utf16Index, "x": $0.x,
                          "y": $0.y, "advance": $0.advance, "inkX": $0.inkX, "inkY": $0.inkY,
                          "inkWidth": $0.inkWidth, "inkHeight": $0.inkHeight] }
    }
    for face in OpenTypeTextFace.allCases where face.isRoman(for: .stixTwo) {
        let bytes = try OpenTypeMathResources.stixTextData(face)
        let base = try OpenTypeStyledTextShaper(data: bytes, face: face, pointSize: nominal.value)
        defer { try? base.close() }
        for value in sizes {
            let direct = try OpenTypeStyledTextShaper(data: bytes, face: face, pointSize: value)
            defer { try? direct.close() }
            for sample in samples {
                let atNominal = try base.shapeExpandedText(sample), actual = try direct.shapeExpandedText(sample)
                let factor = value / nominal.value
                #expect(atNominal.width.isFinite && actual.width.isFinite && actual.width >= 0)
                let nominalIDs = atNominal.glyphs.map { Int($0.id.rawValue) }
                let directIDs = actual.glyphs.map { Int($0.id.rawValue) }
                rows.append(["face": face.rawValue, "fontSHA256": try face.resource().binarySHA256.hex,
                    "sample": sample, "nominalSize": nominal.value, "directSize": value,
                    "nominalGlyphs": entries(atNominal), "directGlyphs": entries(actual),
                    "sameGlyphs": nominalIDs == directIDs,
                    "sameClusters": atNominal.glyphs.map(\.utf16Index) == actual.glyphs.map(\.utf16Index),
                    "nominalWidth": atNominal.width, "directWidth": actual.width,
                    "affineWidth": atNominal.width * factor, "widthDelta": actual.width - atNominal.width * factor])
            }
            for (baseScalar, command) in [(UInt32(105), TextAccentCommand.acute), (UInt32(97), .acute)] {
                let atNominal = try base.shapeExpandedAccent(base: baseScalar, command: command)
                let actual = try direct.shapeExpandedAccent(base: baseScalar, command: command)
                rows.append(["face": face.rawValue, "fontSHA256": try face.resource().binarySHA256.hex,
                    "accentBase": baseScalar, "accent": command.rawValue, "nominalSize": nominal.value,
                    "directSize": value, "nominalGlyphs": entries(atNominal), "directGlyphs": entries(actual),
                    "sameGlyphs": atNominal.glyphs.map(\.id) == actual.glyphs.map(\.id),
                    "sameClusters": atNominal.glyphs.map(\.utf16Index) == actual.glyphs.map(\.utf16Index),
                    "nominalWidth": atNominal.width, "directWidth": actual.width,
                    "affineWidth": atNominal.width * value / nominal.value,
                    "widthDelta": actual.width - atNominal.width * value / nominal.value])
            }
        }
    }
    #expect(rows.count == 84)
    if ProcessInfo.processInfo.environment["RHOE_E26_ACTIVE_GRANT"]?.hasPrefix("E26.e26-text-direct-shaping02.") == true {
        let evidence = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Evidence/Admission/E26/Checks/e26-text-direct-shaping02/direct-size.json")
        let data = try JSONSerialization.data(withJSONObject: ["kind":"E26.STIXDirectSizeObservations.v1", "rows":rows], options: [.sortedKeys, .prettyPrinted])
        try data.write(to: evidence, options: .withoutOverwriting)
    }
}
