import Foundation
import Testing
@testable import SwiftMathGallery

/// A sleep that returns only when the test lets it, so the debounce runs
/// step by step without a real clock.
@MainActor private final class ManualSleep {
    private var waiting: [CheckedContinuation<Void, any Error>] = []
    private(set) var durations: [Duration] = []

    var pending: Int { waiting.count }

    var sleep: PlaygroundSettler.Sleep {
        { duration in try await self.wait(duration) }
    }

    private func wait(_ duration: Duration) async throws {
        durations.append(duration)
        try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    /// Waits until `count` sleeps are pending.
    func until(_ count: Int) async {
        while waiting.count < count { await Task.yield() }
    }

    /// Ends the sleep that started `index`-th among the pending ones.
    func fire(_ index: Int = 0) {
        waiting.remove(at: index).resume()
    }

    /// Ends every pending sleep as a cancelled `Task.sleep` would.
    func cancelAll() {
        let all = waiting
        waiting = []
        for continuation in all { continuation.resume(throwing: CancellationError()) }
    }
}

@MainActor @Suite struct PlaygroundSettlerTests {
    private let clock = ManualSleep()
    private let model = GalleryModel()

    private func settler() -> PlaygroundSettler { PlaygroundSettler(sleep: clock.sleep) }

    /// Settles the model's source with no wait, as the first edit does.
    private func settled(_ settler: PlaygroundSettler, at source: String) async {
        model.playgroundSource = source
        #expect(await settler.settle(settler.snapshot(of: model)))
        #expect(settler.settled == source)
    }

    /// Starts the debounce for the model's current source, as the view's
    /// task does on each edit, and waits until it sleeps.
    private func edit(_ settler: PlaygroundSettler, to source: String) async -> Task<Bool, Never> {
        model.playgroundSource = source
        let pending = clock.pending
        let snapshot = settler.snapshot(of: model)
        let task = Task { await settler.settle(snapshot) }
        await clock.until(pending + 1)
        return task
    }

    @Test func anActionBeforeTheDebounceReadsTheNewSource() async {
        let settler = settler()
        await settled(settler, at: "x")
        let typing = await edit(settler, to: "x^2")
        // The preview still waits; Export and Inspect already see x^2.
        #expect(settler.settled == "x")
        let now = settler.snapshot(of: model)
        let request = now.export(.svg, font: .stixTwo)
        #expect(request.source == "x^2")
        #expect(request.font == .stixTwo)
        #expect(request.pointSize == model.pointSize * GalleryModel.playgroundScale)
        model.inspect(now)
        #expect(model.inspected == InspectedFormula(id: "playground", source: "x^2", display: true,
                                                    scale: GalleryModel.playgroundScale))
        #expect(model.showsInspector)
        clock.fire()
        #expect(await typing.value)
        #expect(settler.settled == "x^2")
        #expect(clock.durations == [PlaygroundSettler.defaultDelay])
    }

    @Test func aPresetIsExportedWithItsOwnSourceAndStyle() async throws {
        let settler = settler()
        model.playgroundDisplay = false
        await settled(settler, at: "x")
        let preset = try #require(Showcase.all.first)
        // What a preset button does, then Export at once.
        model.playgroundDisplay = true
        let typing = await edit(settler, to: preset.source)
        let request = settler.snapshot(of: model).export(.pdf, font: .kaTeXFonts)
        #expect(request.source == preset.source)
        #expect(request.display)
        #expect(settler.settled == "x")
        clock.cancelAll()
        #expect(await typing.value == false)
    }

    @Test func aStyleSwitchAfterAnEditKeepsTheEdit() async {
        let settler = settler()
        await settled(settler, at: "x")
        let typing = await edit(settler, to: #"\frac{a}{b}"#)
        model.playgroundDisplay = false
        model.pointSize = 36
        let now = settler.snapshot(of: model)
        #expect(now.source == #"\frac{a}{b}"#)
        #expect(!now.display)
        #expect(now.key(.ibmPlex) == FormulaKey(source: #"\frac{a}{b}"#, display: false, font: .ibmPlex,
                                                pointSize: 36 * GalleryModel.playgroundScale))
        let request = now.export(.mathML, font: .kaTeXFonts)
        #expect(!request.display)
        #expect(request.pointSize == 54)
        clock.fire()
        #expect(await typing.value)
    }

    @Test func anEditBackToTheSameSpellingSettlesOnIt() async {
        let settler = settler()
        await settled(settler, at: "x")
        let first = await edit(settler, to: "x^")
        let second = await edit(settler, to: "x")
        // The older edit wakes first and is dropped: it was replaced.
        clock.fire(0)
        #expect(await first.value == false)
        #expect(settler.settled == "x")
        clock.fire(0)
        #expect(await second.value)
        #expect(settler.settled == "x")
        #expect(settler.snapshot(of: model).source == "x")
    }

    @Test func workThatFinishesOutOfOrderIsDropped() async {
        let settler = settler()
        await settled(settler, at: "x")
        let older = await edit(settler, to: "x^2")
        let newer = await edit(settler, to: "x^3")
        // The newer edit wakes first; the older one must not overwrite it.
        clock.fire(1)
        #expect(await newer.value)
        #expect(settler.settled == "x^3")
        clock.fire(0)
        #expect(await older.value == false)
        #expect(settler.settled == "x^3")

        // Results for a preview snapshot: an older one never follows a newer.
        let early = settler.settledSnapshot(of: model)
        let late = settler.settledSnapshot(of: model)
        #expect(late.revision > early.revision)
        #expect(settler.publishes(late))
        #expect(!settler.publishes(early))
        #expect(!settler.publishes(late))
        #expect(settler.publishes(settler.snapshot(of: model)))
    }

    @Test func aCancelledSettleChangesNothing() async {
        let settler = settler()
        await settled(settler, at: "x")
        let typing = await edit(settler, to: #"\frac{a}{"#)
        clock.cancelAll()
        #expect(await typing.value == false)
        #expect(settler.settled == "x")
    }

    @Test func anEmptyPreviewFollowsAtOnce() async {
        let settler = settler()
        await settled(settler, at: "x")
        let clearing = await edit(settler, to: "")
        clock.fire()
        #expect(await clearing.value)
        #expect(settler.settled == "")
        // From an empty preview the next edit shows without a wait.
        await settled(settler, at: "y")
        #expect(clock.durations.count == 1)
    }

    @Test func snapshotsKeepUnicodeIntact() async throws {
        let settler = settler()
        let text = #"α + 𝑥 + \text{Größe 👋🏽} = ∑_{ι} é"#
        await settled(settler, at: "x")
        let typing = await edit(settler, to: text)
        let now = settler.snapshot(of: model)
        #expect(now.source == text)
        #expect(now.source.utf16.count == text.utf16.count)
        #expect(now.export(.png, font: .ibmPlex).source == text)
        #expect(now.inspected.source == text)
        clock.fire()
        #expect(await typing.value)
        #expect(settler.settled == text)
        #expect(settler.settledSnapshot(of: model).source.unicodeScalars.elementsEqual(text.unicodeScalars))
        // An export draws the exact text it was given.
        let greek = settler.snapshot(source: #"α + \text{Größe}"#, display: true, pointSize: 22)
        let markup = try String(decoding: Export.data(greek.export(.mathML, font: .kaTeXFonts)), as: UTF8.self)
        #expect(markup.contains("α"))
        #expect(markup.contains("Größe"))
    }

    @Test func revisionsOnlyGrow() {
        let settler = settler()
        let revisions = (0..<5).map { _ in settler.snapshot(of: model).revision }
        #expect(revisions == revisions.sorted())
        #expect(Set(revisions).count == revisions.count)
    }
}
