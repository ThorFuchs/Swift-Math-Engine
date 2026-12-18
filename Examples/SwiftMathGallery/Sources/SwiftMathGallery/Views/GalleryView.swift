import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The whole gallery: KaTeX's documentation in the sidebar, its examples drawn
/// live by SwiftMath in the detail, a playground for your own formulas, and an
/// inspector that measures whatever you pick.
public struct GalleryView: View {
    @State private var model: GalleryModel

    /// The gallery, on the scene that the `GalleryScene` launch argument names,
    /// or on its home page.
    public init() {
        _model = State(initialValue: GalleryModel(scene: GalleryScene.launch))
    }

    public var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
        } detail: {
            NavigationStack {
                Detail(model: model)
                    .inspector(isPresented: $model.showsInspector) {
                        InspectorView(model: model)
                            .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
                    }
            }
        }
        .searchable(text: $model.search, placement: .sidebar, prompt: "Search commands")
        .toolbar { GalleryToolbar(model: model) }
        .focusedSceneValue(\.galleryModel, model)
        #if os(iOS)
        .task {
            // Screenshots of an iPad show the sidebar beside the detail, as on a Mac.
            guard GalleryScene.launch != nil, UIDevice.current.userInterfaceIdiom == .pad,
                  let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        #endif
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
            case .home:
                HomeView(model: model)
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
            Section {
                Label("Home", systemImage: "sparkles")
                    .tag(SidebarItem.home)
                Label("Playground", systemImage: "pencil.and.scribble")
                    .tag(SidebarItem.playground)
            }
            ForEach(model.catalogue.pages) { page in
                Section(page.title) {
                    ForEach(Array(page.sections.enumerated()), id: \.offset) { index, section in
                        Label(section.title, systemImage: section.symbol)
                            .badge(section.count)
                            .tag(SidebarItem.section(page: page.id, index: index))
                    }
                }
            }
        }
        .navigationTitle("SwiftMath")
    }
}

/// Font, comparison and size in one Liquid Glass group, the inspector in
/// its own.
struct GalleryToolbar: ToolbarContent {
    @Bindable var model: GalleryModel

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Picker("Font", selection: $model.font) {
                ForEach(GalleryFont.allCases) { Text($0.title).tag($0) }
            }
            #if os(macOS)
            .pickerStyle(.segmented)
            #else
            .pickerStyle(.menu)
            #endif
            .disabled(model.compare)
            .help("The font that draws every formula")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            Toggle(isOn: $model.compare.animation(.smooth)) {
                Label("Compare fonts", systemImage: "rectangle.split.3x1")
            }
            .help("Draw every formula with all three fonts side by side")
            Menu {
                Picker("Size", selection: $model.pointSize) {
                    ForEach(GalleryModel.pointSizes, id: \.self) { Text("\(Int($0)) pt").tag($0) }
                }
            } label: {
                Label("Size", systemImage: "textformat.size")
            }
            .help("Formula size")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            Button("Inspector", systemImage: "sidebar.trailing") {
                withAnimation(.smooth) { model.showsInspector.toggle() }
            }
            .help("Show the measurements of the formula you pick")
        }
    }
}
