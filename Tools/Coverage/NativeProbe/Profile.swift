// `NativeCoverageProbe --profile`: where the time of one native render goes.
// Times the font owners that every render builds, and whole public renders.
import Foundation
import SwiftMathNative
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

func runProfile() throws {
    func time(_ name: String, _ count: Int = 20, _ body: () throws -> Void) {
        let start = DispatchTime.now()
        do { for _ in 0..<count { try body() } } catch { print("PROFILE \(name): error \(error)"); return }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6 / Double(count)
        print("PROFILE \(name): " + String(format: "%.2f", ms) + " ms")
    }
    let registry = try RegistrySnapshot.everydaySourceShared()
    time("registry selections") {
        _ = try registry.operatorDelimiterSelection(); _ = try registry.tableSelection()
        _ = try registry.authoringSelection(); _ = try registry.featureSelection()
    }
    time("KaTeX owner") {
        let owner = try KaTeXFontProvider(context: .everydaySource, operatorSelection: registry.operatorDelimiterSelection(),
            tableSelection: registry.tableSelection(), authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
        try owner.close()
    }
    time("STIX bytes") { _ = try OpenTypeMathResources.mathData(.stixTwo) }
    let stix = try OpenTypeMathResources.mathData(.stixTwo), stixID = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    time("STIX decode") { _ = try OpenTypeFontData(bytes: Array(stix), resource: stixID.font, mathSHA256: stixID.mathSHA256) }
    _ = try OpenTypeFontData(bytes: Array(stix), resource: stixID.font, mathSHA256: stixID.mathSHA256)
    time("OpenType owner shared") {
        let owner = try OpenTypeFontProvider(data: stix, identity: stixID, profile: .openTypeSharedText,
            physicalRoleData: OpenTypeMathResources.accentRolesData(.stixTwo), decorationRoleData: OpenTypeMathResources.decorationRolesData(.stixTwo))
        try owner.close()
    }
    let engine = FormulaRenderer(textFallback: .disabled)
    for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
        for (label, source) in [("x", "x"), ("fraction", "\\frac{a}{b}+\\sqrt{x}"), ("text fallback", "\\text{a}x"), ("rejected", "\\notacommand")] {
            time("render \(backend.rawValue) \(label)", 10) {
                do { _ = try engine.render(RenderRequest(tex: source, output: .pdf(backend))) } catch is FormulaFailure {}
            }
        }
    }
}
