import Foundation
import SwiftMathML
import SwiftMathNative
import SwiftMathTypst

// `swift run QuickStart [FORMULA]` renders a formula in every output format
// and writes the drawings to ./quickstart-output.
let tex = CommandLine.arguments.dropFirst().first
    ?? #"\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}"#
let output = URL(fileURLWithPath: "quickstart-output", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

do {
    // Presentation MathML for the web, with the CSS it expects.
    let mathML = try MathMLEngine().render(tex, mode: .display)
    print("MathML:", mathML.markup.prefix(72), "…")

    // Native Typst math, which takes the Typst document's font.
    let typst = try TypstEngine().render(tex, mode: .display)
    print("Typst: ", typst.markup, "(\(typst.fidelity))")

    // Drawings with the packaged fonts, the same on macOS, iOS and Linux.
    let renderer = FormulaRenderer()
    let drawings: [(String, OutputFormat)] = [
        ("formula.svg", .svg(.stixTwo)),
        ("formula.png", .png(.kaTeXFonts, pixelsPerPoint: 2)),
        ("formula.pdf", .pdf(.ibmPlex))
    ]
    for (name, format) in drawings {
        let result = try renderer.render(RenderRequest(tex: tex, mode: .display, output: format, pointSize: 24))
        try result.data.write(to: output.appendingPathComponent(name))
        print("Wrote  quickstart-output/\(name) (\(result.data.count) bytes)")
    }
} catch let failure as FormulaFailure {
    // A formula that KaTeX would reject fails with KaTeX's message and the span it is about.
    for diagnostic in failure.diagnostics { print("error:", diagnostic.message) }
    exit(2)
}
