import SwiftUI

/// One example: the formula, drawn by the selected engine or by all three,
/// and its source, which the reader can edit and reset. Its controls sit on
/// Liquid Glass; the reset button flows out of them when the source changes.
struct ExampleCard: View {
    @Bindable var model: GalleryModel
    let example: GalleryExample
    @State private var exporting: ExportRequest?
    @State private var hovering = false
    @Namespace private var glass

    private var source: String { model.source(of: example) }
    private var edited: Bool { source != example.source }
    private var inspected: Bool { model.showsInspector && model.inspected?.id == example.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            formulas
            HStack(alignment: .center, spacing: 10) {
                TextField("TeX", text: Binding(get: { source }, set: { model.setSource($0, of: example) }), axis: .vertical)
                    .font(.system(.callout, design: .monospaced))
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                controls
            }
        }
        .padding(16)
        .background(.background, in: .rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(inspected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator.opacity(0.5)),
                              lineWidth: inspected ? 2 : 1)
        }
        .shadow(color: .black.opacity(hovering ? 0.12 : 0.05), radius: hovering ? 16 : 8, y: hovering ? 6 : 3)
        .scaleEffect(hovering ? 1.004 : 1)
        .overlay(alignment: .topTrailing) {
            if hovering, let time = renderTime {
                Text("\(time, format: .number.precision(.fractionLength(1))) ms")
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .glassEffect(.regular, in: .capsule)
                    .padding(10)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .accessibilityLabel("Drawn in \(time, format: .number.precision(.fractionLength(1))) milliseconds")
            }
        }
        .onHover { inside in withAnimation(.smooth(duration: 0.25)) { hovering = inside } }
        .animation(.smooth, value: inspected)
        .exportSheet($exporting)
    }

    /// Reset, inspect and the action menu, merged into one glass shape.
    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if edited {
                    Button("Reset", systemImage: "arrow.uturn.backward") {
                        withAnimation(.smooth) { model.setSource(example.source, of: example) }
                    }
                    .labelStyle(.iconOnly)
                    .help("Restore the documented example")
                    .buttonStyle(.glass)
                    .glassEffectID("reset", in: glass)
                }
                Button("Inspect", systemImage: "ruler") {
                    withAnimation(.smooth) { model.inspect(source, display: example.display, id: example.id) }
                }
                .labelStyle(.iconOnly)
                .help("Measure this formula in the inspector")
                .buttonStyle(.glass)
                .glassEffectID("inspect", in: glass)
                actions
                    .glassEffectID("actions", in: glass)
            }
        }
        .animation(.smooth, value: edited)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(engine.title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .glassEffect(.regular.tint(engine.tint.opacity(0.25)), in: .capsule)
            FittedFormula(key: key(engine), store: model.store)
        }
        .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
    }

    private func key(_ engine: GalleryEngine) -> FormulaKey {
        FormulaKey(source: source, display: example.display, engine: engine, pointSize: model.pointSize)
    }

    private var renderTime: Double? {
        guard case .rendered(let formula) = model.store.state(key(model.engines.first ?? model.engine)) else { return nil }
        return formula.milliseconds
    }

    private var actions: some View {
        Menu {
            Button("Open in Playground", systemImage: "pencil.and.scribble") {
                model.openInPlayground(source, display: example.display)
            }
            Button("Inspect", systemImage: "ruler") { model.inspect(source, display: example.display, id: example.id) }
            Divider()
            Button("Copy TeX", systemImage: "doc.on.doc") { Clipboard.copy(source) }
            Button("Copy MathML", systemImage: "chevron.left.forwardslash.chevron.right") {
                if let markup = try? Export.mathML(source, display: example.display) { Clipboard.copy(markup) }
            }
            Divider()
            ForEach(ExportFormat.allCases) { format in
                Button("Export \(format.title)…", systemImage: format.symbol) {
                    exporting = ExportRequest(source: source, display: example.display, engine: model.engine,
                                              pointSize: model.pointSize, format: format)
                }
            }
        } label: {
            Label("Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .buttonStyle(.glass)
        .fixedSize()
        .accessibilityLabel("Actions")
    }
}
