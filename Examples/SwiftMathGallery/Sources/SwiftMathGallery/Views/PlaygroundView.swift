import SwiftUI

/// Write a formula and watch SwiftMath draw it as you type: on Liquid Glass,
/// with every engine if you compare them, the part of the source an error
/// names marked, and its measurements and MathML a click away.
struct PlaygroundView: View {
    @Bindable var model: GalleryModel
    /// The source a moment after the last keystroke, so typing stays fluid.
    @State private var settled = ""
    @State private var mathML = ""
    @State private var exporting: ExportRequest?
    @State private var showsMathML = false
    @Namespace private var glass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                presets
                editor
                controls
                ForEach(model.engines) { engine in
                    canvas(engine)
                }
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
            .padding(24)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background { AuroraBackground().ignoresSafeArea() }
        .navigationTitle("Playground")
        .exportSheet($exporting)
        .task(id: model.playgroundSource) {
            if !settled.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.2)) { settled = model.playgroundSource }
        }
        .task(id: [settled, model.playgroundDisplay ? "display" : "inline"]) {
            mathML = (try? Export.mathML(settled, display: model.playgroundDisplay)) ?? ""
            if model.inspected?.id == "playground" {
                model.inspected = InspectedFormula(id: "playground", source: settled, display: model.playgroundDisplay)
            }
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

    private var editor: some View {
        TextEditor(text: $model.playgroundSource)
            .font(.system(.title3, design: .monospaced))
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .scrollContentBackground(.hidden)
            .padding(14)
            .frame(minHeight: 110, maxHeight: 220)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .accessibilityLabel("TeX source")
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Picker("Style", selection: $model.playgroundDisplay.animation(.smooth)) {
                    Text("Display").tag(true)
                    Text("Inline").tag(false)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                Button(showsMathML ? "Hide MathML" : "MathML", systemImage: "chevron.left.forwardslash.chevron.right") {
                    withAnimation(.smooth) { showsMathML.toggle() }
                }
                .buttonStyle(.glass)
                .glassEffectID("mathml", in: glass)
                Button("Inspect", systemImage: "ruler") {
                    model.inspect(settled, display: model.playgroundDisplay, id: "playground")
                }
                .buttonStyle(.glass)
                .glassEffectID("inspect", in: glass)
                Menu("Export", systemImage: "square.and.arrow.up") {
                    ForEach(ExportFormat.allCases) { format in
                        Button(format.title, systemImage: format.symbol) {
                            exporting = ExportRequest(source: settled, display: model.playgroundDisplay,
                                                      engine: model.engine, pointSize: model.pointSize * 1.5, format: format)
                        }
                    }
                }
                .buttonStyle(.glassProminent)
                .fixedSize()
                .glassEffectID("export", in: glass)
            }
            .labelStyle(.titleAndIcon)
        }
    }

    private func canvas(_ engine: GalleryEngine) -> some View {
        let key = FormulaKey(source: settled, display: model.playgroundDisplay, engine: engine, pointSize: model.pointSize * 1.5)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(engine.title)
                    .font(.headline)
                Spacer()
                if case .rendered(let formula) = model.store.state(key) {
                    Text("\(formula.milliseconds, format: .number.precision(.fractionLength(1))) ms")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            FittedFormula(key: key, store: model.store)
                .frame(minHeight: 120)
            if case .failed(let failure) = model.store.state(key), !failure.spans.isEmpty {
                Text(Self.marking(settled, failure.spans))
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .glassEffect(.regular.tint(.red.opacity(0.15)), in: .rect(cornerRadius: 14))
                    .accessibilityLabel("The part of the source the error names")
            }
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    /// The source with the byte ranges an error names marked in red.
    static func marking(_ source: String, _ spans: [Range<Int>]) -> AttributedString {
        var text = AttributedString(source)
        let utf8 = source.utf8
        for span in spans where span.lowerBound >= 0 && span.upperBound <= utf8.count {
            let lower = utf8.index(utf8.startIndex, offsetBy: span.lowerBound)
            var upper = utf8.index(utf8.startIndex, offsetBy: span.upperBound)
            if lower == upper, upper < source.endIndex { upper = source.unicodeScalars.index(after: upper) }
            guard let range = Range(lower..<upper, in: text) else { continue }
            text[range].foregroundColor = Color.red
            text[range].backgroundColor = Color.red.opacity(0.18)
            text[range].underlineStyle = Text.LineStyle.single
        }
        return text
    }
}
