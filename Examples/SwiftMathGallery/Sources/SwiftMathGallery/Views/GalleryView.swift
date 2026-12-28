import SwiftUI

/// The whole gallery: KaTeX's documentation in the sidebar, its examples drawn
/// live by SwiftMath in the detail, a playground for your own formulas, and an
/// inspector that measures whatever you pick.
public struct GalleryView: View {
    @State private var model: GalleryModel
    @Environment(\.horizontalSizeClass) private var width

    /// True on iPhone and in a narrow iPad window, where one column shows at a time.
    private var narrow: Bool { width == .compact }

    /// The gallery, on the scene that the `GalleryScene` launch argument names,
    /// or on its home page.
    public init() {
        _model = State(initialValue: GalleryModel(scene: GalleryScene.launch))
    }

    public var body: some View {
        NavigationSplitView {
            Sidebar(model: model, narrow: narrow)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
        } detail: {
            NavigationStack {
                Detail(model: model)
                    .toolbarTitleDisplayMode(.inline)
                    .toolbar { GalleryToolbar(model: model, narrow: narrow) }
            }
            .inspector(isPresented: $model.showsInspector) {
                inspector
                    .inspectorColumnWidth(min: 280, ideal: 320, max: 420)
            }
        }
        .searchable(text: $model.search, placement: .sidebar, prompt: "Search commands")
        .onSubmit(of: .search) { if narrow, model.isSearching { model.selection = .search } }
        .onChange(of: model.selection) { model.selectionChanged() }
        .focusedSceneValue(\.galleryModel, model)
        .preferredColorScheme(GalleryScene.appearance)
    }

    /// The inspector beside the content, or in a narrow window as a sheet,
    /// which needs its own way out: in landscape it covers the whole screen.
    /// The button isn't in a toolbar, since an inspector's toolbar items show
    /// in the bar of the page behind it.
    @ViewBuilder private var inspector: some View {
        if narrow {
            InspectorView(model: model)
                .safeAreaBar(edge: .top) {
                    HStack {
                        Text("Inspector").font(.headline).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Done") { model.showsInspector = false }
                            .buttonStyle(.glass)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
        } else {
            InspectorView(model: model)
        }
    }
}

private struct Detail: View {
    @Bindable var model: GalleryModel

    var body: some View {
        if model.isSearching {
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
                            examples: examples, showsSection: false, webURL: pageInfo?.webURL,
                            webTitle: pageInfo?.webTitle ?? "")
            case .search, nil:
                ContentUnavailableView("Choose a section", systemImage: "function",
                                       description: Text("Every example of KaTeX's documentation and the notation of chemistry, drawn by Swift Math Engine."))
            }
        }
    }
}

private struct Sidebar: View {
    @Bindable var model: GalleryModel
    let narrow: Bool

    var body: some View {
        List(selection: $model.selection) {
            if narrow, model.isSearching {
                // The detail with the results is a tap away here.
                Section {
                    Label("Show Examples", systemImage: "magnifyingglass")
                        .badge(model.searchResults.count)
                        .tag(SidebarItem.search)
                }
            }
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
        .navigationTitle("Swift Math Engine")
    }
}

/// Font, comparison and size in one Liquid Glass group, the inspector in
/// its own.
struct GalleryToolbar: ToolbarContent {
    @Bindable var model: GalleryModel
    let narrow: Bool

    var body: some ToolbarContent {
        if narrow { narrowItems } else { wideItems }
    }

    /// One menu for how formulas are drawn: a narrow bar has no room for more.
    @ToolbarContentBuilder private var narrowItems: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                fontPicker.pickerStyle(.inline)
                compareToggle
                sizePicker.pickerStyle(.menu)
            } label: {
                Label("Font and Size", systemImage: "textformat.size")
            }
            inspectorButton
        }
    }

    private var fontPicker: some View {
        Picker("Font", selection: $model.font) {
            ForEach(GalleryFont.allCases) { Text($0.title).tag($0) }
        }
        .disabled(model.compare)
    }

    private var sizePicker: some View {
        Picker("Size", selection: $model.pointSize) {
            ForEach(GalleryModel.pointSizes, id: \.self) { Text("\(Int($0)) pt").tag($0) }
        }
    }

    private var compareToggle: some View {
        Toggle(isOn: $model.compare.animation(.smooth)) {
            Label("Compare fonts", systemImage: "rectangle.split.3x1")
        }
        .help("Draw every formula with all three fonts side by side")
    }

    private var inspectorButton: some View {
        Button("Inspector", systemImage: "sidebar.trailing") {
            withAnimation(.smooth) { model.showsInspector.toggle() }
        }
        .help("Show the measurements of the formula you pick")
    }

    @ToolbarContentBuilder private var wideItems: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            fontPicker
            #if os(macOS)
            .pickerStyle(.segmented)
            #else
            .pickerStyle(.menu)
            #endif
            .help("The font that draws every formula")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            compareToggle
            Menu {
                sizePicker
            } label: {
                Label("Size", systemImage: "textformat.size")
            }
            .help("Formula size")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            inspectorButton
        }
    }
}
