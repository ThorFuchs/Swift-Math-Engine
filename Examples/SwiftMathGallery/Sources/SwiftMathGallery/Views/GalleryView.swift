import SwiftUI

/// The whole gallery: KaTeX's documentation in the sidebar, its examples drawn
/// live by SwiftMath in the detail, and a playground for your own formulas.
public struct GalleryView: View {
    @State private var model = GalleryModel()

    public init() {}

    public var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 320)
        } detail: {
            NavigationStack {
                Detail(model: model)
            }
        }
        .searchable(text: $model.search, placement: .sidebar, prompt: "Search commands")
        .toolbar { GalleryToolbar(model: model) }
    }
}

private struct Detail: View {
    @Bindable var model: GalleryModel

    var body: some View {
        if !model.search.trimmingCharacters(in: .whitespaces).isEmpty {
            ExampleList(model: model, title: "Search", subtitle: "\(model.searchResults.count) examples",
                        examples: model.searchResults, showsSection: true)
        } else {
            switch model.selection {
            case .playground:
                PlaygroundView(model: model)
            case .section(let page, let index):
                let examples = model.catalogue.examples(page: page, section: index)
                let pageInfo = model.catalogue.pages.first { $0.id == page }
                ExampleList(model: model, title: examples.first?.section ?? "",
                            subtitle: "\(pageInfo?.title ?? "") · \(examples.count) examples",
                            examples: examples, showsSection: false, webURL: pageInfo?.webURL)
            case nil:
                ContentUnavailableView("Choose a section", systemImage: "function",
                                       description: Text("Every example of KaTeX's documentation, drawn by SwiftMath."))
            }
        }
    }
}

private struct Sidebar: View {
    @Bindable var model: GalleryModel

    var body: some View {
        List(selection: $model.selection) {
            Label("Playground", systemImage: "pencil.and.scribble")
                .tag(SidebarItem.playground)
            ForEach(model.catalogue.pages) { page in
                Section(page.title) {
                    ForEach(Array(page.sections.enumerated()), id: \.offset) { index, section in
                        HStack {
                            Text(section.title)
                            Spacer()
                            Text("\(section.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                        .tag(SidebarItem.section(page: page.id, index: index))
                    }
                }
            }
        }
        .navigationTitle("SwiftMath")
    }
}

struct GalleryToolbar: ToolbarContent {
    @Bindable var model: GalleryModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Picker("Engine", selection: $model.engine) {
                ForEach(GalleryEngine.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .disabled(model.compare)
            Toggle(isOn: $model.compare) {
                Label("Compare engines", systemImage: "rectangle.split.3x1")
            }
            .help("Draw every formula with all three engines side by side")
            Menu {
                Picker("Size", selection: $model.pointSize) {
                    ForEach([16.0, 22, 28, 36], id: \.self) { Text("\(Int($0)) pt").tag($0) }
                }
            } label: {
                Label("Size", systemImage: "textformat.size")
            }
        }
    }
}
