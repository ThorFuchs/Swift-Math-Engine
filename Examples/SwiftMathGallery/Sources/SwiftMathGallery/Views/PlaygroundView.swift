import SwiftUI
import SwiftHighlight
import SwiftHighlightSwiftUI
import SwiftHighlightEditor
import SwiftMathEditing

/// Write a formula and watch SwiftMath draw it as you type: in a LaTeX code
/// editor that knows KaTeX's commands, on Liquid Glass, with every font if
/// you compare them, and its measurements and MathML a click away.
struct PlaygroundView: View {
    @Bindable var model: GalleryModel
    /// The source a moment after the last keystroke, so typing stays fluid;
    /// actions read the live source through a snapshot instead.
    @State private var settler = PlaygroundSettler()
    @State private var selection: TextSelection?
    @State private var problems: [MathLanguageService.Problem] = []
    /// The source the problems were found in.
    @State private var problemSource = ""
    @State private var diagnostics: [CodeDiagnostic] = []
    @State private var mathML = ""
    @State private var exporting: ExportRequest?
    @State private var showsMathML = false
    @Namespace private var glass
    @Environment(\.horizontalSizeClass) private var width

    private var editing: FormulaEditing { FormulaEditing(mode: model.playgroundDisplay ? .display : .inline) }
    private var narrow: Bool { width == .compact }
    private var cursor: Int? { FormulaEditing.cursor(of: selection, in: model.playgroundSource) }
    private var settled: String { settler.settled }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                presets
                VStack(alignment: .leading, spacing: 10) {
                    editor
                    assistance
                }
                controls
                if !problems.isEmpty {
                    problemList
                        .transition(.blurReplace)
                }
                formulas
                if showsMathML {
                    Text(mathML)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        .transition(.blurReplace)
                }
            }
            .padding(narrow ? 16 : 24)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Playground")
        .exportSheet($exporting)
        .task(id: model.playgroundSource) {
            await settler.settle(settler.snapshot(of: model), animation: .smooth(duration: 0.2))
        }
        .task(id: [settled, model.playgroundDisplay ? "display" : "inline"]) {
            // One snapshot of the preview's source and style, so the MathML
            // and the problems describe the same text in the same style.
            let shown = settler.settledSnapshot(of: model)
            let markup = (try? Export.mathML(shown.source, display: shown.display)) ?? ""
            // Problems describe the settled text; the editor moves the ones
            // it has with each edit, so it only gets new ones for its text.
            let found = FormulaEditing(mode: shown.display ? .display : .inline).problems(in: shown.source)
            guard !Task.isCancelled, settler.publishes(shown) else { return }
            mathML = markup
            problemSource = shown.source
            withAnimation(.smooth) { problems = found }
            if shown.source == model.playgroundSource { diagnostics = FormulaEditing.diagnostics(found) }
            // The inspector follows what is typed now, like Inspect, so it
            // never goes back to a source older than the one it shows.
            if model.inspected?.id == "playground" { model.inspected = settler.snapshot(of: model).inspected }
        }
    }

    /// Formulas to start from, on a row of glass buttons.
    private var presets: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Showcase.all, id: \.title) { item in
                        Button(item.title) {
                            withAnimation(.smooth) {
                                model.playgroundSource = item.source
                                model.playgroundDisplay = true
                            }
                        }
                        .buttonStyle(.glass)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollIndicators(.hidden)
    }

    /// The LaTeX editor: syntax colours, KaTeX's meaning of each command,
    /// closing and matching brackets, and the problems the parser finds.
    private var editor: some View {
        CodeEditor(text: $model.playgroundSource, selection: $selection, language: "latex")
            .codeTheme(.xcode)
            .codeLineNumbers(false)
            .codeFolding(false)
            .codeLineWrapping(true)
            .codeBracketClosing()
            .codeBracketMatching()
            .codeSemanticHighlights(editing.semanticHighlights(in: model.playgroundSource))
            .codeDiagnostics(diagnostics)
            .padding(10)
            .frame(minHeight: 110, maxHeight: 240)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .accessibilityLabel("TeX source")
    }

    /// The argument the cursor is in, and the commands that complete what is
    /// typed before it.
    @ViewBuilder private var assistance: some View {
        let source = model.playgroundSource
        if let cursor {
            if let help = editing.signature(in: source, at: cursor) {
                Text(FormulaEditing.signatureText(help))
                    .font(.system(.callout, design: .monospaced))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                    .accessibilityLabel("Arguments of \(help.command.name)")
            }
            if let completion = editing.completions(in: source, at: cursor), !completion.suggestions.isEmpty {
                ScrollView(.horizontal) {
                    GlassEffectContainer(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(completion.suggestions.prefix(12), id: \.self) { suggestion in
                                Button {
                                    accept(suggestion, replacing: completion.range)
                                } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(suggestion.label)
                                            .font(.system(.callout, design: .monospaced))
                                        if !suggestion.detail.isEmpty {
                                            Text(suggestion.detail)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.glass)
                                .help(suggestion.command?.example ?? suggestion.label)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .scrollIndicators(.hidden)
                .accessibilityLabel("Completions")
            }
        }
    }

    private func accept(_ suggestion: MathLanguageService.Suggestion, replacing range: Range<Int>) {
        let (text, cursor) = FormulaEditing.accept(suggestion, replacing: range, in: model.playgroundSource)
        model.playgroundSource = text
        selection = FormulaEditing.selection(at: cursor, in: text)
    }

    /// Every problem once, whichever fonts are shown; a click selects it.
    private var problemList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(problems.enumerated()), id: \.offset) { _, problem in
                Button {
                    // Only a problem of the text in the editor selects.
                    guard problemSource == model.playgroundSource else { return }
                    selection = FormulaEditing.selection(of: problem.range, in: problemSource)
                } label: {
                    Label(problem.message, systemImage: problem.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(problem.severity == .error ? .red : .orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Select the part of the source this is about")
            }
        }
        .font(.callout)
        .padding(14)
        .glassEffect(.regular.tint(.red.opacity(0.12)), in: .rect(cornerRadius: 18))
    }

    /// The formula in each shown font; a failure that every font shares,
    /// such as a parse error, once.
    @ViewBuilder private var formulas: some View {
        let keys = model.fonts.map { key($0) }
        if let failure = model.store.sharedFailure(keys) {
            FailureLabel(failure: failure)
                .padding(20)
                .glassEffect(.regular, in: .rect(cornerRadius: 28))
        } else {
            ForEach(model.fonts) { font in
                canvas(font)
            }
        }
    }

    private func key(_ font: GalleryFont) -> FormulaKey {
        FormulaKey(source: settled, display: model.playgroundDisplay, font: font,
                   pointSize: model.pointSize * GalleryModel.playgroundScale)
    }

    private var controls: some View {
        // Icons alone where the titles don't fit, as on iPhone, and two rows
        // where the largest text sizes need them.
        ViewThatFits(in: .horizontal) {
            controlRow.labelStyle(.titleAndIcon)
            controlRow.labelStyle(.iconOnly)
            VStack(alignment: .leading, spacing: 10) {
                stylePicker
                actions
            }
            .labelStyle(.iconOnly)
        }
    }

    private var controlRow: some View {
        HStack(spacing: 10) {
            stylePicker
            Spacer()
            actions
        }
    }

    private var stylePicker: some View {
        Picker("Style", selection: $model.playgroundDisplay.animation(.smooth)) {
            Text("Display").tag(true)
            Text("Inline").tag(false)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private var actions: some View {
        HStack(spacing: 10) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button(showsMathML ? "Hide MathML" : "MathML", systemImage: "chevron.left.forwardslash.chevron.right") {
                        withAnimation(.smooth) { showsMathML.toggle() }
                    }
                    .buttonStyle(.glass)
                    .glassEffectID("mathml", in: glass)
                    Button("Inspect", systemImage: "ruler") {
                        // What is typed now, not the preview a moment behind it.
                        model.inspect(settler.snapshot(of: model))
                    }
                    .buttonStyle(.glass)
                    .glassEffectID("inspect", in: glass)
                }
            }
            // Outside the glass container: on iOS the open menu lies over the
            // other buttons, which in one container with it take its taps.
            Menu("Export", systemImage: "square.and.arrow.up") {
                ExportItems(fonts: model.fonts, title: \.title) { format, font in
                    exporting = settler.snapshot(of: model).export(format, font: font)
                }
            }
            .buttonStyle(.glassProminent)
            .fixedSize()
        }
    }

    private func canvas(_ font: GalleryFont) -> some View {
        let formulaKey = key(font)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(font.title)
                    .font(.headline)
                Spacer()
                if GalleryScene.showsRenderTimes, case .rendered(let formula) = model.store.state(formulaKey) {
                    Text("\(formula.milliseconds, format: .number.precision(.fractionLength(1))) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            FittedFormula(key: formulaKey, store: model.store)
                .frame(minHeight: 120)
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }
}
