import SwiftUI

/// What SwiftMath measured for the formula you picked: its box on each
/// font, how long each took to draw, and its MathML.
struct InspectorView: View {
    @Bindable var model: GalleryModel
    @State private var mathML = ""

    var body: some View {
        Group {
            if let formula = model.inspected {
                Form {
                    Section("Formula") {
                        FittedFormula(key: key(formula, model.font), store: model.store)
                            .padding(.vertical, 6)
                        Text(formula.source)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                        LabeledContent("Style", value: formula.display ? "Display" : "Inline")
                        LabeledContent("Size", value: "\(Int(model.pointSize * formula.scale)) pt")
                    }
                    ForEach(GalleryFont.allCases) { font in
                        Section(font.title) {
                            Measurements(key: key(formula, font), store: model.store)
                        }
                    }
                    Section("MathML") {
                        Text(mathML)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Button("Copy TeX", systemImage: "doc.on.doc") { Clipboard.copy(formula.source) }
                            Button("Copy MathML", systemImage: "chevron.left.forwardslash.chevron.right") { Clipboard.copy(mathML) }
                        }
                        .buttonStyle(.glass)
                    }
                }
                .formStyle(.grouped)
                .task(id: formula) {
                    mathML = (try? Export.mathML(formula.source, display: formula.display)) ?? ""
                }
            } else {
                ContentUnavailableView("No formula", systemImage: "scope",
                                       description: Text("Choose Inspect in a formula's menu, or its ruler button."))
            }
        }
        // No navigation title: on iOS it would replace the title of the page behind.
    }

    private func key(_ formula: InspectedFormula, _ font: GalleryFont) -> FormulaKey {
        FormulaKey(source: formula.source, display: formula.display, font: font,
                   pointSize: model.pointSize * formula.scale)
    }
}

/// One font's box and render time for a formula.
private struct Measurements: View {
    let key: FormulaKey
    let store: FormulaStore

    var body: some View {
        Group {
            switch store.state(key) {
            case .rendered(let formula):
                if GalleryScene.showsRenderTimes {
                    LabeledContent("Render time") {
                        Text("\(formula.milliseconds, format: .number.precision(.fractionLength(1))) ms")
                            .monospacedDigit()
                    }
                }
                if let metrics = formula.metrics {
                    row("Width", metrics.advance.value)
                    row("Height", metrics.ascent.value)
                    row("Depth", metrics.descent.value)
                    row("Math axis", metrics.mathAxis.value)
                }
            case .failed(let failure) where failure.isEmptyFrame:
                Label("No ink to measure: the box is empty", systemImage: "eye.slash")
                    .foregroundStyle(.secondary)
                    .help(failure.message)
            case .failed(let failure):
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            case nil:
                ProgressView().controlSize(.small)
            }
        }
        .task(id: key) { await store.load(key) }
    }

    private func row(_ title: String, _ points: Double) -> some View {
        LabeledContent(title) {
            Text("\(points, format: .number.precision(.fractionLength(2))) pt").monospacedDigit()
        }
    }
}
