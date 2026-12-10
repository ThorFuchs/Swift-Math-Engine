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
    let registry = try RegistrySnapshot.w24EverydaySourceShared()
    time("registry selections") {
        _ = try registry.operatorDelimiterSelection(); _ = try registry.tableSelection()
        _ = try registry.authoringSelection(); _ = try registry.featureSelection()
    }
    time("KaTeX owner") {
        let owner = try KaTeXFontProvider(context: .w24EverydaySource, operatorSelection: registry.operatorDelimiterSelection(),
            tableSelection: registry.tableSelection(), authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
        try owner.close()
    }
    time("STIX W24 bytes") { _ = try OpenTypeMathResources.stixW24Data() }
    let w24 = try OpenTypeMathResources.stixW24Data(), w24ID = try OpenTypeMathResourceIdentity.stixW24()
    time("STIX W24 decode") { _ = try OpenTypeFontData(bytes: Array(w24), resource: w24ID.font, mathSHA256: w24ID.mathSHA256) }
    let decoded = try OpenTypeFontData(bytes: Array(w24), resource: w24ID.font, mathSHA256: w24ID.mathSHA256)
    time("STIX W24 inventory") { _ = try OpenTypeW24FontInventory(data: decoded) }
    time("OpenType owner W24") {
        let owner = try OpenTypeFontProvider(data: w24, identity: w24ID, profile: .openTypeW24)
        try owner.close()
    }
    let w26 = try OpenTypeMathResources.stixW26DotlessData(), w26ID = try OpenTypeW26DotlessContract.resources
    time("OpenType owner W26 shared") {
        let owner = try OpenTypeFontProvider(data: w26, identity: w26ID, profile: .openTypeMacroSharedV15,
            physicalRoleData: OpenTypeMathResources.w26AccentRolesData(), decorationRoleData: OpenTypeMathResources.w26DecorationRolesData())
        try owner.close()
    }
    let engine = HeadlessEngine()
    for backend in [HeadlessBackend.kaTeXFonts, .openType, .ibmPlex] {
        for (label, source) in [("x", "x"), ("fraction", "\\frac{a}{b}+\\sqrt{x}"), ("text fallback", "\\text{a}x"), ("rejected", "\\notacommand")] {
            time("render \(backend.rawValue) \(label)", 10) {
                do { _ = try engine.render(HeadlessRequest(tex: source, output: .pdf(backend))) } catch is HeadlessFailure {}
            }
        }
    }
}
