// Measures sample formulas with KaTeX 0.19.1 (Swift-KaTeX) and with the
// engine's KaTeX-font backend, in ems of the formula's font size.
//
// Usage: ParityProbe <samples.jsonl> <results.jsonl>
// Each sample is {"group", "key", "source", "modes"}. A sample is measured in
// the first of its modes, inline before display, that KaTeX accepts.
//
// KaTeX's height and depth come from the struts (`katex-strut`) of its HTML, which carry the
// box of every line base exactly. Its width is the laid-out width of the
// formula in WebKit, measured by Swift-KaTeX; it is taken for inline formulas
// only, since a display formula fills its line.
import AppKit
import Foundation
import KaTeX
import SwiftMathNative

struct Sample: Decodable { let group: String; let key: String; let source: String; let modes: [String] }
/// `lines`: KaTeX broke the formula into lines (`\\` or `\newline` outside any
/// group). Each line is a base of its own, so the struts give the tallest line,
/// not the stacked block, and only the width compares.
/// `fallback`: the formula has a character KaTeX has no metrics for. KaTeX
/// counts it as an empty box while the browser draws it in a fallback font,
/// so KaTeX's own numbers do not describe what it draws.
struct Box: Encodable { var width: Double?; let height: Double; let depth: Double; var lines: Bool? = nil; var fallback: Bool? = nil }
struct Row: Encodable {
    let group: String; let key: String; let source: String
    var mode: String? = nil
    var katex: Box? = nil
    var ours: Box? = nil
    var katexError: String? = nil
    var oursError: String? = nil
}

/// KaTeX sets `.katex` at 1.21 times the surrounding font size.
let katexScale = 1.21
/// KaTeX's settings as the engine's defaults: no size cap, nothing trusted.
let katexOptions = KaTeXOptions(strict: .ignore, maxExpand: 1000, maxSize: 1_000_000, trust: false)
/// The same with strict errors: KaTeX then reports its first nonstrict input,
/// which names a character without metrics.
let strictOptions = KaTeXOptions(strict: .error, maxExpand: 1000, maxSize: 1_000_000, trust: false)
let missingMetrics = ["No character metrics", "Unrecognized Unicode character"]
let newline = try NSRegularExpression(pattern: #"class="[^"]*\bnewline""#)
let strut = try NSRegularExpression(pattern: #"class="(?:katex-)?strut" style="height:(-?[0-9.]+)em;(?:vertical-align:(-?[0-9.]+)em;)?""#)

/// The height and depth of KaTeX's HTML: the highest and deepest line base.
@MainActor func struts(_ html: String) -> (height: Double, depth: Double)? {
    var height = -Double.infinity, depth = -Double.infinity
    let range = NSRange(html.startIndex..., in: html)
    for match in strut.matches(in: html, range: range) {
        guard let total = Range(match.range(at: 1), in: html).flatMap({ Double(html[$0]) }) else { continue }
        let align = Range(match.range(at: 2), in: html).flatMap { Double(html[$0]) } ?? 0
        height = max(height, total + align); depth = max(depth, -align)
    }
    return height.isFinite ? (height, depth) : nil
}

@MainActor func run(_ samplesPath: String, _ resultsPath: String) async throws {
    let decoder = JSONDecoder()
    let samples = try String(contentsOfFile: samplesPath, encoding: .utf8).split(separator: "\n")
        .map { try decoder.decode(Sample.self, from: Data($0.utf8)) }
    let ours = FormulaRenderer(textFallback: .disabled)
    let size = 100.0
    var rows: [Row] = []
    for sample in samples {
        var row = Row(group: sample.group, key: sample.key, source: sample.source)
        var rejection: String?
        for mode in ["inline", "display"] where sample.modes.contains(mode) {
            let html: String
            do {
                html = try KaTeXEngine.shared.renderHTML(sample.source, displayMode: mode == "display", options: katexOptions)
            } catch {
                rejection = String(String(describing: error).prefix(200))
                continue
            }
            // An accepted formula without struts is a measuring failure, not a rejection.
            guard let box = struts(html) else { row.katexError = "no struts in KaTeX's HTML"; break }
            row.mode = mode
            row.katex = Box(width: nil, height: box.height, depth: box.depth)
            if newline.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)) != nil { row.katex?.lines = true }
            do {
                _ = try KaTeXEngine.shared.renderHTML(sample.source, displayMode: mode == "display", options: strictOptions)
            } catch {
                let message = String(describing: error)
                if missingMetrics.contains(where: message.contains) { row.katex?.fallback = true }
            }
            break
        }
        if let mode = row.mode {
            do {
                let result = try ours.render(RenderRequest(tex: sample.source, mode: mode == "display" ? .display : .inline,
                                                             output: .svg(.kaTeXFonts), pointSize: size))
                if let m = result.metrics {
                    row.ours = Box(width: m.advance.value / size, height: m.ascent.value / size, depth: m.descent.value / size)
                } else {
                    row.oursError = "no metrics"
                }
            } catch {
                row.oursError = String(String(describing: error).prefix(200))
            }
        } else if row.katexError == nil {
            row.katexError = "KaTeX rejects every mode: " + (rejection ?? "no mode")
        }
        rows.append(row)
    }
    // Widths of the inline formulas, laid out by WebKit in batches.
    let renderer = KaTeXRenderer()
    await renderer.prewarm()
    let inline = rows.indices.filter { rows[$0].mode == "inline" }
    for start in stride(from: 0, to: inline.count, by: 32) {
        let batch = Array(inline[start..<min(start + 32, inline.count)])
        let requests = batch.map { KaTeXRenderer.Request(rows[$0].source, displayMode: false, fontSize: 64, options: katexOptions) }
        let results = try await renderer.render(batch: requests)
        for (index, result) in zip(batch, results) {
            if case .success(let artwork) = result {
                rows[index].katex?.width = Double(artwork.widthEm - 2 * Artwork.marginEm) / katexScale
            }
        }
        FileHandle.standardError.write(Data("widths \(min(start + 32, inline.count))/\(inline.count)\n".utf8))
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var out = Data()
    for row in rows { out += try encoder.encode(row); out += Data("\n".utf8) }
    try out.write(to: URL(fileURLWithPath: resultsPath))
}

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write(Data("usage: ParityProbe <samples.jsonl> <results.jsonl>\n".utf8))
    exit(2)
}
// WebKit draws in an offscreen window, which needs the application object.
NSApplication.shared.setActivationPolicy(.prohibited)
Task { @MainActor in
    do {
        try await run(args[1], args[2])
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("ParityProbe: \(error)\n".utf8))
        exit(1)
    }
}
RunLoop.main.run()
