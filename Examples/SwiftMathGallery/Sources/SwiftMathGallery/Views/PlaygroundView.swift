import SwiftUI

/// Write a formula and watch SwiftMath draw it as you type.
struct PlaygroundView: View {
    @Bindable var model: GalleryModel
    /// The source a moment after the last keystroke, so typing stays fluid.
    @State private var settled = ""
    @State private var mathML = ""
    @State private var exporting: ExportRequest?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                editor
                HStack {
                    Picker("Style", selection: $model.playgroundDisplay) {
                        Text("Display").tag(true)
                        Text("Inline").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    Spacer()
                    Menu("Export", systemImage: "square.and.arrow.up") {
                        ForEach(ExportFormat.allCases) { format in
                            Button(format.title) {
                                exporting = ExportRequest(source: settled, display: model.playgroundDisplay,
                                                          engine: model.engine, pointSize: model.pointSize * 1.5, format: format)
                            }
                        }
                    }
                    .fixedSize()
                }
                ForEach(model.engines) { engine in
                    VStack(alignment: .leading, spacing: 8) {
                        if model.compare { Text(engine.title).font(.headline) }
                        FittedFormula(key: FormulaKey(source: settled, display: model.playgroundDisplay, engine: engine,
                                                      pointSize: model.pointSize * 1.5), store: model.store)
                            .padding(16)
                            .background(.background, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.6)))
                    }
                }
                DisclosureGroup("MathML") {
                    Text(mathML)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
            }
            .padding(20)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Playground")
        .exportSheet($exporting)
        .task(id: model.playgroundSource) {
            if !settled.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            settled = model.playgroundSource
        }
        .task(id: [settled, model.playgroundDisplay ? "display" : "inline"]) {
            mathML = (try? Export.mathML(settled, display: model.playgroundDisplay)) ?? ""
        }
    }

    private var editor: some View {
        TextEditor(text: $model.playgroundSource)
            .font(.system(.body, design: .monospaced))
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .scrollContentBackground(.hidden)
            .padding(10)
            .frame(minHeight: 120, maxHeight: 220)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("TeX source")
    }
}
