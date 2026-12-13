import Foundation
import SwiftUI
import Testing
import SwiftHighlight
import SwiftMathGalleryEditing
@testable import SwiftMathGallery

@MainActor @Suite struct FormulaStoreTests {
    private func key(_ source: String, _ font: GalleryFont = .kaTeXFonts) -> FormulaKey {
        FormulaKey(source: source, display: true, font: font, pointSize: 22)
    }

    @Test func keepsTheMostRecentlyShownFormulas() {
        let store = FormulaStore(capacity: 10)
        for index in 0..<10 { store.store(.failed(FormulaFailure("\(index)")), for: key("\(index)")) }
        #expect(store.states.count == 10)
        // Showing the first formula again makes it recent; the eleventh
        // evicts the oldest down to 90% of the capacity.
        store.store(.failed(FormulaFailure("0")), for: key("0"))
        store.store(.failed(FormulaFailure("10")), for: key("10"))
        #expect(store.states.count == 9)
        #expect(store.state(key("0")) != nil)
        #expect(store.state(key("10")) != nil)
        #expect(store.state(key("1")) == nil)
        #expect(store.state(key("2")) == nil)
    }

    @Test func drawsAndKeepsAFormula() async {
        let store = FormulaStore()
        await store.load(key(#"\frac{a}{b}"#))
        guard case .rendered(let formula)? = store.state(key(#"\frac{a}{b}"#)) else {
            Issue.record("not drawn"); return
        }
        #expect(formula.milliseconds >= 0)
        #expect(formula.dark == nil)
    }

    @Test func aParseErrorIsSharedByEveryFont() async {
        let store = FormulaStore()
        let keys = GalleryFont.allCases.map { key(#"\frac{a}{"#, $0) }
        #expect(store.sharedFailure(keys) == nil)
        for key in keys { await store.load(key) }
        let failure = store.sharedFailure(keys)
        #expect(failure != nil)
        #expect(failure?.spans.isEmpty == false)
        // One font is not a comparison.
        #expect(store.sharedFailure([keys[0]]) == nil)
    }

    @Test func formulasThatSetColoursAreDrawnTwice() {
        #expect(key(#"\color{red} x"#).setsOwnColors)
        #expect(!key("x").setsOwnColors)
    }
}

@MainActor @Suite struct GalleryModelTests {
    @Test func loadsKaTeXsDocumentation() {
        let model = GalleryModel()
        #expect(!model.catalogue.pages.isEmpty)
        #expect(model.catalogue.allExamples.count > 500)
    }

    @Test func sizeStepsStayInTheMenu() {
        let model = GalleryModel()
        model.pointSize = GalleryModel.pointSizes.last!
        model.stepSize(1)
        #expect(model.pointSize == GalleryModel.pointSizes.last!)
        model.stepSize(-1)
        #expect(model.pointSize == GalleryModel.pointSizes[GalleryModel.pointSizes.count - 2])
    }

    @Test func comparingShowsEveryFont() {
        let model = GalleryModel()
        model.font = .stixTwo
        #expect(model.fonts == [.stixTwo])
        model.compare = true
        #expect(model.fonts == GalleryFont.allCases)
    }

    @Test func theInspectorMeasuresThePlaygroundAtItsSize() {
        let model = GalleryModel()
        model.inspect("x", display: true, id: "playground", scale: GalleryModel.playgroundScale)
        #expect(model.inspected?.scale == 1.5)
        #expect(model.showsInspector)
    }

    @Test func editsAreKeptUntilReset() throws {
        let model = GalleryModel()
        let example = try #require(model.catalogue.allExamples.first)
        model.setSource("y", of: example)
        #expect(model.source(of: example) == "y")
        model.setSource(example.source, of: example)
        #expect(model.edits.isEmpty)
    }
}

/// The SwiftUI side of the playground's editing. The logic itself is tested
/// in Editing/Tests, on every platform.
@Suite struct PlaygroundEditorTests {
    private let editing = PlaygroundEditing(display: true)

    @Test func problemsBecomeEditorDiagnostics() throws {
        let problems = editing.problems(in: #"\frac{a}{"#)
        let diagnostic = try #require(PlaygroundEditing.diagnostics(problems).first)
        #expect(diagnostic.severity == .error)
        #expect(diagnostic.source == "KaTeX")
        #expect(editing.problems(in: #"\frac{a}{b}"#).isEmpty)
    }

    @Test func selectionsAndOffsetsRoundTrip() {
        let text = "α + 𝑥 + \\beta"
        for offset in [0, 1, 4, 6, text.utf16.count] {
            let selection = PlaygroundEditing.selection(at: offset, in: text)
            #expect(PlaygroundEditing.cursor(of: selection, in: text) == offset)
        }
        #expect(PlaygroundEditing.cursor(of: nil, in: text) == nil)
    }

    @Test func aProblemsRangeBecomesASelection() {
        let text = #"\frac{a}{b}"#
        let selection = PlaygroundEditing.selection(of: 1..<5, in: text)
        #expect(PlaygroundEditing.cursor(of: selection, in: text) == 5)
    }

    @Test func signatureMarksTheActiveArgument() throws {
        let help = try #require(editing.signature(in: #"\frac{a}{b}"#, at: 9))
        let text = PlaygroundEditing.signatureText(help)
        #expect(String(text.characters) == help.label)
        #expect(text.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test func semanticHighlightsKeepTheirScopes() {
        let highlights = editing.semanticHighlights(in: #"\sum_{i=1}^n \alpha_i \text{ok}"#)
        #expect(!highlights.isEmpty)
        #expect(highlights.allSatisfy { !$0.scope.isEmpty })
    }
}
