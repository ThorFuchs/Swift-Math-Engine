import SwiftUI

/// One example: the formula, drawn by the selected engine or by all three,
/// and its source, which the reader can edit and reset.
struct ExampleCard: View {
    @Bindable var model: GalleryModel
    let example: GalleryExample
    @State private var exporting: ExportRequest?

    private var source: String { model.source(of: example) }
    private var edited: Bool { source != example.source }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            formulas
            HStack(alignment: .top, spacing: 8) {
                TextField("TeX", text: Binding(get: { source }, set: { model.setSource($0, of: example) }), axis: .vertical)
                    .font(.system(.callout, design: .monospaced))
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(8)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                if edited {
                    Button("Reset", systemImage: "arrow.uturn.backward") { model.setSource(example.source, of: example) }
                        .labelStyle(.iconOnly)
                        .help("Restore the documented example")
                }
                actions
            }
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.6)))
        .exportSheet($exporting)
    }

    @ViewBuilder private var formulas: some View {
        let engines = model.engines
        if engines.count == 1, let engine = engines.first {
            FittedFormula(key: key(engine), store: model.store)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { ForEach(engines) { labelled($0) } }
                VStack(alignment: .leading, spacing: 12) { ForEach(engines) { labelled($0) } }
            }
        }
    }

    private func labelled(_ engine: GalleryEngine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(engine.title).font(.caption).foregroundStyle(.secondary)
            FittedFormula(key: key(engine), store: model.store)
        }
        .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
    }

    private func key(_ engine: GalleryEngine) -> FormulaKey {
        FormulaKey(source: source, display: example.display, engine: engine, pointSize: model.pointSize)
    }

    private var actions: some View {
        Menu {
            Button("Open in Playground", systemImage: "pencil.and.scribble") {
                model.openInPlayground(source, display: example.display)
            }
            Button("Copy TeX", systemImage: "doc.on.doc") { Clipboard.copy(source) }
            Button("Copy MathML", systemImage: "chevron.left.forwardslash.chevron.right") {
                if let markup = try? Export.mathML(source, display: example.display) { Clipboard.copy(markup) }
            }
            Divider()
            ForEach(ExportFormat.allCases) { format in
                Button("Export \(format.title)…") {
                    exporting = ExportRequest(source: source, display: example.display, engine: model.engine,
                                              pointSize: model.pointSize, format: format)
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuIndicator(.hidden)
        .buttonStyle(.borderless)
        .fixedSize()
        .accessibilityLabel("Actions")
    }
}
