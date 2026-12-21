import Foundation
import Testing
import SwiftMathReference
@testable import SwiftMathGallery

/// The demonstrations of the examples that draw no ink by themselves
/// (issue #27), and every example of the catalogue in every font. Each
/// render is the gallery's own: `FormulaStore.render`, a PDF at padding 0,
/// 22 pt.
@Suite struct DemonstrationTests {
    private static let catalogue = ReferenceCatalogue.katexDocumentation

    private static func key(_ source: String, display: Bool, _ font: GalleryFont) -> FormulaKey {
        FormulaKey(source: source, display: display, font: font, pointSize: 22)
    }

    private static func metrics(_ state: FormulaState) -> [Double]? {
        guard case .rendered(let formula) = state, let metrics = formula.metrics else { return nil }
        return [metrics.advance.value, metrics.ascent.value, metrics.descent.value]
    }

    private static func same(_ a: [Double], _ b: [Double]) -> Bool {
        zip(a, b).allSatisfy { abs($0 - $1) < 0.01 }
    }

    @Test func everyDemonstrationNamesAnExampleOfTheCatalogue() {
        let examples = Dictionary(uniqueKeysWithValues: Self.catalogue.allExamples.map { ($0.id, $0) })
        #expect(Demonstration.byExample.count == 40)
        for (id, demonstration) in Demonstration.byExample {
            let example = examples[id]
            #expect(example != nil, "\(id) is not in the catalogue")
            #expect(demonstration.source != demonstration.control, "\(id)")
            #expect(!demonstration.explanation.isEmpty, "\(id)")
            if let example { #expect(Demonstration.of(example) == demonstration) }
        }
    }

    @Test(arguments: GalleryFont.allCases)
    func everyDemonstrationAndItsControlDraw(font: GalleryFont) {
        var drawn = 0
        for (id, demonstration) in Demonstration.byExample.sorted(by: { $0.key < $1.key }) {
            let shown = FormulaStore.render(Self.key(demonstration.source, display: demonstration.display, font))
            let control = FormulaStore.render(Self.key(demonstration.control, display: demonstration.display, font))
            guard let with = Self.metrics(shown), let without = Self.metrics(control) else {
                Issue.record("\(id) in \(font.title): the demonstration or its control did not draw")
                continue
            }
            drawn += 1
            switch demonstration.kind {
            case .space, .strut, .size:
                // The command changes the box: wider, narrower or taller.
                #expect(!Self.same(with, without), "\(id) in \(font.title) draws like its control")
            case .definition, .comment, .noOp:
                // A definition draws its expansion; a comment or \relax nothing.
                #expect(Self.same(with, without), "\(id) in \(font.title): \(with) vs \(without)")
            case .lineControl, .environment:
                break
            }
            if demonstration.looksLikeControl {
                #expect(Self.same(with, without), "\(id) in \(font.title) is said to look like its control")
            }
        }
        #expect(drawn == 40)
    }

    /// No example of the catalogue is left as an unexplained error or an
    /// empty box: each draws by itself, or its box is empty and it has a
    /// demonstration.
    @Test(arguments: GalleryFont.allCases)
    func everyExampleDrawsOrHasADemonstration(font: GalleryFont) async {
        let examples = Self.catalogue.allExamples
        #expect(examples.count == 1_424)
        let parts = max(2, ProcessInfo.processInfo.activeProcessorCount / GalleryFont.allCases.count)
        let size = (examples.count + parts - 1) / parts
        let results = await withTaskGroup(of: (direct: Int, demonstrated: Int, unhandled: [String]).self) { group in
            for start in stride(from: 0, to: examples.count, by: size) {
                let slice = Array(examples[start..<min(start + size, examples.count)])
                group.addTask {
                    var direct = 0, demonstrated = 0
                    var unhandled: [String] = []
                    for example in slice {
                        switch FormulaStore.render(Self.key(example.source, display: example.mode == .display, font)) {
                        case .rendered:
                            direct += 1
                        case .failed(let failure) where failure.isEmptyFrame && Demonstration.of(example) != nil:
                            demonstrated += 1
                        case .failed(let failure):
                            unhandled.append("\(example.id) \(example.source): \(failure.message)")
                        }
                    }
                    return (direct, demonstrated, unhandled)
                }
            }
            var total = (direct: 0, demonstrated: 0, unhandled: [String]())
            for await part in group {
                total.direct += part.direct
                total.demonstrated += part.demonstrated
                total.unhandled += part.unhandled
            }
            return total
        }
        #expect(results.unhandled.isEmpty, "\(font.title): \(results.unhandled.sorted())")
        #expect(results.direct == 1_384, "\(font.title)")
        #expect(results.demonstrated == 40, "\(font.title)")
        #expect(results.direct + results.demonstrated == examples.count)
    }

    @Test func anEmptyBoxIsNotAnErrorButAMalformedFormulaIs() {
        guard case .failed(let empty) = FormulaStore.render(Self.key(#"\quad"#, display: false, .kaTeXFonts)) else {
            Issue.record(#"\quad alone drew"#); return
        }
        #expect(empty.isEmptyFrame)
        guard case .failed(let malformed) = FormulaStore.render(Self.key(#"\frac{a}{"#, display: false, .kaTeXFonts)) else {
            Issue.record("a malformed fraction drew"); return
        }
        #expect(!malformed.isEmptyFrame)
        #expect(!malformed.spans.isEmpty)
    }

    @MainActor @Test func aDemonstrationNeverReplacesTheCardsSource() throws {
        let model = GalleryModel()
        let example = try #require(model.catalogue.allExamples.first { $0.id == "functions/5/3/16" })
        let demonstration = try #require(Demonstration.of(example))
        #expect(model.source(of: example) == #"\quad"#)
        // An edit, even a malformed one, stays the card's source.
        model.setSource(#"\frac{a}{"#, of: example)
        #expect(model.source(of: example) == #"\frac{a}{"#)
        // "Try example" hands the demonstration to the playground only.
        model.openInPlayground(demonstration.source, display: demonstration.display)
        #expect(model.selection == .playground)
        #expect(model.playgroundSource == #"a\quad b"#)
        #expect(model.source(of: example) == #"\frac{a}{"#)
        model.setSource(example.source, of: example)
        #expect(model.edits.isEmpty)
        // Examples that draw by themselves have none.
        let fraction = try #require(model.catalogue.allExamples.first { $0.source.hasPrefix(#"\frac"#) })
        #expect(Demonstration.of(fraction) == nil)
    }
}
