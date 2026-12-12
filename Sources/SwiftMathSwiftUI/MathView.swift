import SwiftUI
import SwiftMathModel
import SwiftMathQuartz
import SwiftMathNative

/// A formula from KaTeX input, drawn natively as vectors. It aligns with
/// surrounding text on its baseline and follows the environment's primary
/// colour; a formula that sets its own colours keeps them, with black drawn
/// as white in dark mode.
///
/// ```swift
/// MathView(#"E = mc^2"#)
/// MathView(#"\sum_{n=1}^\infty \frac{1}{n^2} = \frac{\pi^2}{6}"#, mode: .display)
/// ```
///
/// A formula that cannot be drawn shows its source text; ``renderingFailure``
/// says why.
@MainActor public struct MathView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let light: QuartzPDFArtifact?
    private let dark: QuartzPDFArtifact?
    private let paints: Bool
    private let label: String
    private let failure: HeadlessFailure?

    /// A view that draws `tex` once, when it is created.
    ///
    /// - Parameters:
    ///   - tex: KaTeX input, without surrounding `$` delimiters.
    ///   - mode: `.display` for a displayed formula, `.inline` for one inside text.
    ///   - backend: the fonts to draw with.
    ///   - pointSize: the nominal size of the formula's text.
    ///   - options: KaTeX's render options: macros, `throwOnError`, `errorColor` and `trust`.
    ///   - accessibilityLabel: what assistive technologies read; defaults to the input.
    public init(_ tex: String, mode: HeadlessMode = .inline, backend: HeadlessBackend = .openType,
                pointSize: Double = 20, options: RenderOptions = .init(), accessibilityLabel: String? = nil) {
        label = accessibilityLabel ?? tex
        let engine = HeadlessEngine()
        func artifact(_ foreground: HeadlessColor) throws -> HeadlessResult {
            try engine.render(.init(tex: tex, mode: mode, output: .pdf(backend), pointSize: pointSize, padding: 0,
                                    foreground: foreground, options: options))
        }
        // Each stored constant is assigned once, after the throwing work.
        let drawn: (light: QuartzPDFArtifact?, dark: QuartzPDFArtifact?, paints: Bool, failure: HeadlessFailure?)
        do {
            let black = try artifact(.black)
            let ownColors = black.nativeLayout?.displayList.operations.contains {
                if case .setFillColor = $0 { true } else { false }
            } ?? false
            let white = try ownColors ? artifact(.init(red: 1, green: 1, blue: 1)).nativePDF : black.nativePDF
            drawn = (black.nativePDF, white, ownColors, nil)
        } catch {
            drawn = (nil, nil, false, error as? HeadlessFailure ?? HeadlessFailure(.drawing, String(describing: error)))
        }
        light = drawn.light; dark = drawn.dark; paints = drawn.paints; failure = drawn.failure
    }

    /// Why the formula could not be drawn, if it could not.
    public var renderingFailure: HeadlessFailure? { failure }

    /// The formula, or its source text when it could not be drawn.
    public var body: some View {
        if let artifact = colorScheme == .dark ? dark : light {
            MathDisplayListView(artifact: artifact, accessibilityDescription: label, tintsWithPrimary: !paints)
        } else {
            Text(verbatim: label)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.red)
                .accessibilityLabel(Text(label))
                .help(failure?.message ?? "")
        }
    }
}
