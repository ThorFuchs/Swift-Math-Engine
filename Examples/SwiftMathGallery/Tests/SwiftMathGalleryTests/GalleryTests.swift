import Foundation
import SwiftUI
import Testing
import SwiftHighlight
import SwiftMathEditing
@testable import SwiftMathGallery

@MainActor @Suite struct FormulaStoreTests {
    private func key(_ source: String, _ font: GalleryFont = .kaTeXFonts) -> FormulaKey {
        FormulaKey(source: source, display: true, font: font, pointSize: 22)
    }

    @Test func keepsTheMostRecentlyShownFormulas() {
        let store = FormulaStore(capacity: 10)
        for index in 0..<10 { store.store(.failed(DrawingFailure("\(index)")), for: key("\(index)")) }
        #expect(store.states.count == 10)
        // Showing the first formula again makes it recent; the eleventh
        // evicts the oldest down to 90% of the capacity.
        store.store(.failed(DrawingFailure("0")), for: key("0"))
        store.store(.failed(DrawingFailure("10")), for: key("10"))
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

    @Test func chemistryIsAPageWithExplanations() throws {
        let model = GalleryModel()
        #expect(model.catalogue.pages.map(\.id) == ["functions", "table", "chemistry"])
        let examples = model.catalogue.allExamples.filter { $0.page == "chemistry" }
        #expect(!examples.isEmpty)
        for example in examples {
            let text = try #require(example.explanationText)
            #expect(!text.characters.contains("`"), "\(example.source)")
        }
        model.search = #"\pu"#
        #expect(!model.searchResults.isEmpty)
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

    @Test func theInspectorOffersOnlyTheMathMLOfItsFormula() throws {
        let model = GalleryModel()
        model.inspect("x", display: true, id: "playground")
        let first = try #require(model.inspected)
        let markup = FormulaMarkup(first)
        #expect(markup.text(for: first)?.contains("<mi>x</mi>") == true)
        // Until the next formula's MathML is there, the old one is not offered.
        model.inspect("y", display: true, id: "playground")
        let second = try #require(model.inspected)
        #expect(markup.text(for: second) == nil)
        #expect(FormulaMarkup(second).text(for: second)?.contains("<mi>y</mi>") == true)
        // The same source in the other style is another formula.
        model.inspect("x", display: false, id: "playground")
        let inline = try #require(model.inspected)
        #expect(markup.text(for: inline) == nil)
    }

    @Test func aFormulaWithAnErrorHasNoMathMLToCopy() throws {
        let model = GalleryModel()
        model.inspect(#"\frac{a}{"#, display: true, id: "playground")
        let formula = try #require(model.inspected)
        #expect(FormulaMarkup(formula).text(for: formula) == nil)
    }

    @Test func everyScreenshotSceneShowsWhatItNames() throws {
        for scene in GalleryScene.allCases {
            let model = GalleryModel(scene: scene)
            #expect(model.selection != nil, "\(scene)")
            #expect(model.compare == (scene == .compare || scene == .playground), "\(scene)")
            #expect(model.showsInspector == (scene == .inspector), "\(scene)")
        }
        // The named sections exist in the catalogue.
        let titles = GalleryModel().catalogue.pages.flatMap { $0.sections.map(\.title) }
        for title in ["Environments", "Operators", "Delimiters", "Reactions"] { #expect(titles.contains(title)) }
        #expect(GalleryModel(scene: .playground).selection == .playground)
        #expect(GalleryModel(scene: .inspector).inspected != nil)
    }

    @Test func goingToAPageEndsTheSearch() {
        let model = GalleryModel()
        model.search = #"\frac"#
        #expect(model.isSearching)
        // The results themselves, and going back to the sidebar, keep it.
        for selection in [SidebarItem.search, nil] {
            model.selection = selection
            model.selectionChanged()
            #expect(model.isSearching)
        }
        model.selection = .playground
        model.selectionChanged()
        #expect(!model.isSearching)
        model.search = "  "
        #expect(!model.isSearching)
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

/// The SwiftUI side of the playground's editing. The logic itself is the
/// engine's SwiftMathEditing, tested on every platform.
@Suite struct PlaygroundEditorTests {
    private let editing = FormulaEditing(mode: .display)

    @Test func problemsBecomeEditorDiagnostics() throws {
        let problems = editing.problems(in: #"\frac{a}{"#)
        let diagnostic = try #require(FormulaEditing.diagnostics(problems).first)
        #expect(diagnostic.severity == .error)
        #expect(diagnostic.source == "KaTeX")
        #expect(editing.problems(in: #"\frac{a}{b}"#).isEmpty)
    }

    @Test func selectionsAndOffsetsRoundTrip() {
        let text = "α + 𝑥 + \\beta"
        for offset in [0, 1, 4, 6, text.utf16.count] {
            let selection = FormulaEditing.selection(at: offset, in: text)
            #expect(FormulaEditing.cursor(of: selection, in: text) == offset)
        }
        #expect(FormulaEditing.cursor(of: nil, in: text) == nil)
    }

    @Test func aProblemsRangeBecomesASelection() {
        let text = #"\frac{a}{b}"#
        let selection = FormulaEditing.selection(of: 1..<5, in: text)
        #expect(FormulaEditing.cursor(of: selection, in: text) == 5)
    }

    @Test func signatureMarksTheActiveArgument() throws {
        let help = try #require(editing.signature(in: #"\frac{a}{b}"#, at: 9))
        let text = FormulaEditing.signatureText(help)
        #expect(String(text.characters) == help.label)
        #expect(text.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test func semanticHighlightsKeepTheirScopes() {
        let highlights = editing.semanticHighlights(in: #"\sum_{i=1}^n \alpha_i \text{ok}"#)
        #expect(!highlights.isEmpty)
        #expect(highlights.allSatisfy { !$0.scope.isEmpty })
    }
}
