import SwiftUI
import SwiftMathEngine
import SwiftMathUI

@main
struct SwiftMathGalleryApp: App {
    var body: some Scene { WindowGroup { GalleryView() } }
}

private struct Formula: Identifiable {
    let id: String
    let source: String
    let mode: MathMode
}

private let formulas: [Formula] = [
    .init(id: "Macro and radical", source: #"\sqrt{\half{x}}"#, mode: .inline),
    .init(id: "Fraction and scripts", source: #"\frac{x^2+1}{y_1}"#, mode: .display),
    .init(id: "Operator and delimiters", source: #"\sum_{i=1}^{n}\left(x_i+1\right)"#, mode: .display),
    .init(id: "Matrix", source: #"\begin{matrix}a&b\\c&d\end{matrix}"#, mode: .display)
]

@MainActor
private struct GalleryView: View {
    @State private var profile = ProcessInfo.processInfo.arguments.contains("--opentype") ? 1 : 0
    @State private var results: [String: CompiledMath] = [:]
    @State private var messages: [String] = []
    @State private var mathML = ""
    private let engine = MathEngine()

    var body: some View {
        NavigationStack {
            List {
                Section("Layout profile") {
                    Picker("Profile", selection: $profile) {
                        Text("KaTeX").tag(0)
                        Text("OpenType MATH").tag(1)
                    }.pickerStyle(.segmented)
                }
                Section("Inline baseline") {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("Before")
                        if let expression = results[formulas[0].id] {
                            MathView(expression: expression, options: viewOptions)
                        }
                        Text("after")
                    }
                }
                Section("Formulas") {
                    ForEach(formulas) { formula in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(formula.id).font(.headline)
                            Text(formula.source).font(.caption.monospaced()).textSelection(.enabled)
                            if let expression = results[formula.id] {
                                MathView(expression: expression, options: viewOptions)
                            } else {
                                Text("Compilation unavailable; see diagnostics below.").foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 4)
                    }
                }
                Section("Exports and diagnostics") {
                    ForEach(messages, id: \.self) { Text($0).font(.caption.monospaced()) }
                    if !mathML.isEmpty {
                        DisclosureGroup("Presentation MathML") {
                            Text(mathML).font(.caption2.monospaced()).textSelection(.enabled)
                        }
                    }
                }
            }
            .navigationTitle("Swift Math Gallery")
            .task { prepare() }
            .onChange(of: profile) { _, _ in export() }
        }
    }

    private var viewOptions: MathViewOptions {
        var options = MathViewOptions()
        options.layout.profile = profile == 0 ? .kaTeXCompatible : .openTypeMath
        options.accessibilityDescription = "Mathematical formula"
        return options
    }

    private func prepare() {
        var compiled: [String: CompiledMath] = [:]
        var notices: [String] = []
        for formula in formulas {
            var options = MathCompileOptions()
            options.mode = formula.mode
            options.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "gallery.half")])
            do { compiled[formula.id] = try engine.compile(formula.source, options: options) }
            catch { notices.append("\(formula.id): \(error)") }
        }
        do {
            _ = try engine.compile("x^")
            notices.append("Malformed input: unexpectedly accepted")
        } catch let error as MathCompilationError {
            notices.append("Malformed input: \(error.diagnostics.count) diagnostic(s)")
            do { _ = try engine.compile("x+1"); notices.append("Recovery: compilation succeeded") }
            catch { notices.append("Recovery failed: \(error)") }
        } catch { notices.append("Malformed input error: \(error)") }
        results = compiled
        messages = notices
        export()
    }

    private func export() {
        guard let expression = results[formulas[0].id] else { return }
        do {
            let presentation = try engine.presentationMathML(expression)
            mathML = presentation.markup
            let rendered = try engine.withLayout(expression, options: viewOptions.layout,
                outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
            let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let prefix = profile == 0 ? "katex" : "opentype"
            for (output, ext) in zip(rendered, ["svg", "png", "pdf"]) {
                try output.data.write(to: directory.appendingPathComponent("\(prefix).\(ext)"), options: .atomic)
            }
            try presentation.markup.write(to: directory.appendingPathComponent("presentation.mathml"), atomically: true, encoding: .utf8)
            let message = "\(prefix): MathML, SVG, PNG, PDF saved; \(rendered[0].fonts.count) fonts; baseline \(rendered[0].baseline)"
            messages.removeAll { $0.hasPrefix("\(prefix):") }
            messages.append(message)
            print("SM073: \(message)")
        } catch {
            let message = "Export failed: \(error)"
            messages.append(message)
            print("SM073: \(message)")
        }
    }
}
