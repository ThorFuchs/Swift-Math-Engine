import SwiftUI

/// One example: the formula, drawn by the selected font or by all three,
/// and its source, which the reader can edit and reset. Its controls sit on
/// Liquid Glass; the reset button flows out of them when the source changes.
struct ExampleCard: View {
    @Bindable var model: GalleryModel
    let example: GalleryExample
    @State private var exporting: ExportRequest?
    @State private var hovering = false
    /// The source a moment after the last keystroke: the formula is drawn
    /// from it, so typing doesn't draw every intermediate formula.
    @State private var drawn: String?
    @Namespace private var glass
    @Environment(\.dynamicTypeSize) private var typeSize

    private var source: String { model.source(of: example) }
    private var edited: Bool { source != example.source }
    private var drawnSource: String { drawn ?? source }
    private var inspected: Bool { model.showsInspector && model.inspected?.id == example.id }
    /// A documented command that draws no ink by itself gets a demonstration
    /// beside its own source, which stays as documented or as edited.
    private var demonstration: Demonstration? { Demonstration.of(example) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            formulas
            if let explanation = example.explanationText {
                Text(explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            sourceRow {
                TextField("TeX", text: Binding(get: { source }, set: { model.setSource($0, of: example) }), axis: .vertical)
                    .font(.system(.callout, design: .monospaced))
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    // Without this keyboard, iOS turns f' into f’, which is not the same formula.
                    .keyboardType(.asciiCapable)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                controls
            }
            if let demonstration {
                DemonstrationPanel(model: model, demonstration: demonstration)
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
        .task(id: source) {
            guard drawn != nil, drawn != source else { drawn = source; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            drawn = source
        }
    }

    /// The source beside the controls, or above them at the largest text
    /// sizes, which leave no room beside them.
    private var sourceRow: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                     : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
    }

    /// Reset and inspect, merged into one glass shape, and the action menu.
    /// The menu is outside their glass container: on iOS it lies over the
    /// other buttons when open, which in one container with it take its taps.
    private var controls: some View {
        HStack(spacing: 8) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if edited {
                        Button("Reset", systemImage: "arrow.uturn.backward") {
                            withAnimation(.smooth) {
                                model.setSource(example.source, of: example)
                                drawn = example.source
                            }
                        }
                        .labelStyle(.iconOnly)
                        .help("Restore the documented example")
                        .buttonStyle(.glass)
                        .glassEffectID("reset", in: glass)
                    }
                    Button("Inspect", systemImage: "ruler") {
                        withAnimation(.smooth) { model.inspect(source, display: (example.mode == .display), id: example.id) }
                    }
                    .labelStyle(.iconOnly)
                    .help("Measure this formula in the inspector")
                    .buttonStyle(.glass)
                    .glassEffectID("inspect", in: glass)
                }
            }
            actions
        }
        .animation(.smooth, value: edited)
    }

    @ViewBuilder private var formulas: some View {
        let fonts = model.fonts
        if fonts.count == 1, let font = fonts.first {
            FittedFormula(key: key(font), store: model.store)
        } else if let failure = model.store.sharedFailure(fonts.map { key($0) }) {
            // A parse error is the same in every font: show it once.
            FailureLabel(failure: failure)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { ForEach(fonts) { labelled($0) } }
                VStack(alignment: .leading, spacing: 12) { ForEach(fonts) { labelled($0) } }
            }
        }
    }

    private func labelled(_ font: GalleryFont) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(font.title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .glassEffect(.regular.tint(font.tint.opacity(0.25)), in: .capsule)
            FittedFormula(key: key(font), store: model.store)
        }
        .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
    }

    private func key(_ font: GalleryFont) -> FormulaKey {
        FormulaKey(source: drawnSource, display: (example.mode == .display), font: font, pointSize: model.pointSize)
    }

    private var renderTime: Double? {
        guard case .rendered(let formula) = model.store.state(key(model.fonts.first ?? model.font)) else { return nil }
        return formula.milliseconds
    }

    private var actions: some View {
        Menu {
            Button("Open in Playground", systemImage: "pencil.and.scribble") {
                model.openInPlayground(source, display: (example.mode == .display))
            }
            Button("Inspect", systemImage: "ruler") { model.inspect(source, display: (example.mode == .display), id: example.id) }
            Divider()
            Button("Copy TeX", systemImage: "doc.on.doc") { Clipboard.copy(source) }
            Button("Copy MathML", systemImage: "chevron.left.forwardslash.chevron.right") {
                if let markup = try? Export.mathML(source, display: (example.mode == .display)) { Clipboard.copy(markup) }
            }
            Divider()
            ExportItems(fonts: model.fonts, title: { "Export \($0.title)…" }) { format, font in
                exporting = ExportRequest(source: source, display: (example.mode == .display), font: font,
                                          pointSize: model.pointSize, format: format)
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
