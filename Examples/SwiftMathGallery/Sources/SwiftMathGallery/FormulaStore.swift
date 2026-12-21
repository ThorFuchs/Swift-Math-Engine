import Foundation
import Observation
import SwiftUI
import SwiftMathSwiftUI

/// The three native fonts of SwiftMath.
public enum GalleryFont: String, CaseIterable, Identifiable, Hashable, Sendable {
    case kaTeXFonts, stixTwo, ibmPlex
    public var id: Self { self }
    var title: String {
        switch self {
        case .kaTeXFonts: "KaTeX fonts"
        case .stixTwo: "STIX Two"
        case .ibmPlex: "IBM Plex"
        }
    }
    /// A colour for the font's label.
    var tint: Color {
        switch self {
        case .kaTeXFonts: .blue
        case .stixTwo: .purple
        case .ibmPlex: .teal
        }
    }
    var mathFont: MathFont {
        switch self {
        case .kaTeXFonts: .kaTeXFonts
        case .stixTwo: .stixTwo
        case .ibmPlex: .ibmPlex
        }
    }
}

/// One formula to draw.
struct FormulaKey: Hashable, Sendable {
    let source: String
    let display: Bool
    let font: GalleryFont
    let pointSize: Double

    /// A formula that sets its own colours is drawn once per appearance;
    /// any other is drawn once in black and tinted with the primary colour.
    var setsOwnColors: Bool {
        source.range(of: #"\\(color|textcolor|colorbox|fcolorbox)"#, options: .regularExpression) != nil
    }
}

struct DrawnFormula: Sendable {
    let light: RenderedFormula
    /// Only for a formula that sets its own colours.
    let dark: RenderedFormula?
    let metrics: FormulaMetrics?
    let milliseconds: Double
}

/// Why a formula did not draw, with the source ranges the renderer names.
/// This is the renderer's raw answer; the views decide how to present it.
struct DrawingFailure: Hashable, Sendable {
    let message: String
    let spans: [Range<Int>]
    /// The formula is valid but its box is empty, such as `\quad` or a
    /// definition alone: at the gallery's padding of zero there is no frame
    /// to draw. Not an error in the source.
    let isEmptyFrame: Bool
    init(_ message: String, spans: [Range<Int>] = [], isEmptyFrame: Bool = false) {
        self.message = message; self.spans = spans; self.isEmptyFrame = isEmptyFrame
    }
    init(_ failure: FormulaFailure) {
        let detail = failure.diagnostics.first?.message
        message = detail.map { failure.message + ": " + $0 } ?? failure.message
        spans = failure.diagnostics.flatMap(\.spans).map { $0.start..<max($0.start, $0.end) }
        // Quartz says "Empty output frame; use positive padding" at the
        // output stage, FreeType "Invalid output frame" while drawing.
        isEmptyFrame = failure.diagnostics.isEmpty
            && ((failure.stage == .output && failure.message.hasPrefix("Empty output frame"))
                || (failure.stage == .drawing && failure.message == "Invalid output frame"))
    }
}

enum FormulaState: Sendable {
    case rendered(DrawnFormula)
    case failed(DrawingFailure)
}

/// Draws formulas off the main thread and keeps the most recently shown
/// ones. SwiftMath's native owners live on the thread of one synchronous
/// render, so each render runs whole on one background task.
@MainActor @Observable final class FormulaStore {
    private(set) var states: [FormulaKey: FormulaState] = [:]
    /// How many formulas the store keeps; the least recently shown go first.
    @ObservationIgnored let capacity: Int
    @ObservationIgnored private var lastUse: [FormulaKey: Int] = [:]
    @ObservationIgnored private var clock = 0
    @ObservationIgnored private var inFlight: Set<FormulaKey> = []
    @ObservationIgnored private var running = 0
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private let width = max(2, ProcessInfo.processInfo.activeProcessorCount - 1)

    init(capacity: Int = 800) { self.capacity = max(1, capacity) }

    func state(_ key: FormulaKey) -> FormulaState? { states[key] }

    /// Draws a formula unless the store has it, and marks it as just shown.
    func load(_ key: FormulaKey) async {
        touch(key)
        guard states[key] == nil, !inFlight.contains(key) else { return }
        inFlight.insert(key)
        defer { inFlight.remove(key) }
        if running >= width { await withCheckedContinuation { waiting.append($0) } }
        running += 1
        defer {
            running -= 1
            if !waiting.isEmpty { waiting.removeFirst().resume() }
        }
        guard !Task.isCancelled else { return }
        let state = await Task.detached(priority: .userInitiated) { Self.render(key) }.value
        store(state, for: key)
    }

    /// Keeps a state, evicting the least recently shown formulas past the
    /// capacity.
    func store(_ state: FormulaState, for key: FormulaKey) {
        states[key] = state
        touch(key)
        guard states.count > capacity else { return }
        // Evict down to 90% at once, so eviction doesn't run on every render.
        let keep = max(1, capacity * 9 / 10)
        let oldest = states.keys.sorted { (lastUse[$0] ?? 0) < (lastUse[$1] ?? 0) }.prefix(states.count - keep)
        for evicted in oldest where evicted != key {
            states[evicted] = nil
            lastUse[evicted] = nil
        }
    }

    private func touch(_ key: FormulaKey) {
        clock += 1
        lastUse[key] = clock
    }

    /// The one failure of a formula that failed the same way in every font,
    /// such as a parse error, so it is shown once and not once per font.
    func sharedFailure(_ keys: [FormulaKey]) -> DrawingFailure? {
        guard keys.count > 1 else { return nil }
        var shared: DrawingFailure?
        for key in keys {
            guard case .failed(let failure)? = states[key] else { return nil }
            if let shared, shared != failure { return nil }
            shared = failure
        }
        return shared
    }

    nonisolated static func render(_ key: FormulaKey) -> FormulaState {
        let renderer = FormulaRenderer()
        let start = ContinuousClock.now
        func pdf(_ foreground: RGBAColor) throws -> RenderResult {
            try renderer.render(RenderRequest(tex: key.source, mode: key.display ? .display : .inline,
                output: .pdf(key.font.mathFont), pointSize: key.pointSize, padding: 0, foreground: foreground))
        }
        do {
            let light = try pdf(.black)
            let dark = key.setsOwnColors ? try pdf(RGBAColor(red: 1, green: 1, blue: 1)).renderedFormula : nil
            guard let artifact = light.renderedFormula else {
                return .failed(DrawingFailure("No PDF was drawn"))
            }
            let elapsed = ContinuousClock.now - start
            let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
            return .rendered(.init(light: artifact, dark: dark, metrics: light.metrics, milliseconds: ms))
        } catch let failure as FormulaFailure {
            return .failed(DrawingFailure(failure))
        } catch {
            return .failed(DrawingFailure(String(describing: error)))
        }
    }
}
