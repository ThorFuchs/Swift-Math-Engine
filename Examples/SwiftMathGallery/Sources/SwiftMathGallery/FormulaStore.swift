import Foundation
import Observation
import SwiftUI
import SwiftMathSwiftUI

/// The three native engines of SwiftMath.
public enum GalleryEngine: String, CaseIterable, Identifiable, Hashable, Sendable {
    case kaTeXFonts, stixTwo, ibmPlex
    public var id: Self { self }
    var title: String {
        switch self {
        case .kaTeXFonts: "KaTeX fonts"
        case .stixTwo: "STIX Two"
        case .ibmPlex: "IBM Plex"
        }
    }
    /// A colour for the engine's label.
    var tint: Color {
        switch self {
        case .kaTeXFonts: .blue
        case .stixTwo: .purple
        case .ibmPlex: .teal
        }
    }
    var font: MathFont {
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
    let engine: GalleryEngine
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

/// Why a formula did not draw, with the source ranges the engine names.
struct FormulaFailure: Sendable {
    let message: String
    let spans: [Range<Int>]
    init(_ message: String, spans: [Range<Int>] = []) { self.message = message; self.spans = spans }
    init(_ failure: RenderFailure) {
        let detail = failure.diagnostics.first?.message
        message = detail.map { failure.message + ": " + $0 } ?? failure.message
        spans = failure.diagnostics.flatMap(\.spans).map { $0.start..<max($0.start, $0.end) }
    }
}

enum FormulaState: Sendable {
    case rendered(DrawnFormula)
    case failed(FormulaFailure)
}

/// Draws formulas off the main thread and keeps them. SwiftMath's native
/// owners live on the thread of one synchronous render, so each render runs
/// whole on one background task.
@MainActor @Observable final class FormulaStore {
    private(set) var states: [FormulaKey: FormulaState] = [:]
    @ObservationIgnored private var inFlight: Set<FormulaKey> = []
    @ObservationIgnored private var running = 0
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private let width = max(2, ProcessInfo.processInfo.activeProcessorCount - 1)

    func state(_ key: FormulaKey) -> FormulaState? { states[key] }

    func load(_ key: FormulaKey) async {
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
        states[key] = state
    }

    nonisolated static func render(_ key: FormulaKey) -> FormulaState {
        let engine = FormulaRenderer()
        let start = ContinuousClock.now
        func pdf(_ foreground: RGBAColor) throws -> RenderResult {
            try engine.render(RenderRequest(tex: key.source, mode: key.display ? .display : .inline,
                output: .pdf(key.engine.font), pointSize: key.pointSize, padding: 0, foreground: foreground))
        }
        do {
            let light = try pdf(.black)
            let dark = key.setsOwnColors ? try pdf(RGBAColor(red: 1, green: 1, blue: 1)).renderedFormula : nil
            guard let artifact = light.renderedFormula else {
                return .failed(FormulaFailure("No PDF was drawn"))
            }
            let elapsed = ContinuousClock.now - start
            let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
            return .rendered(.init(light: artifact, dark: dark, metrics: light.metrics, milliseconds: ms))
        } catch let failure as RenderFailure {
            return .failed(FormulaFailure(failure))
        } catch {
            return .failed(FormulaFailure(String(describing: error)))
        }
    }
}
