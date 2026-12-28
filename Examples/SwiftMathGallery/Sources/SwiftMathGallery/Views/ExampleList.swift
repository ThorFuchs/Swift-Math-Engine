import SwiftUI

/// The examples of one section, or of a search, as a column of cards.
struct ExampleList: View {
    @Bindable var model: GalleryModel
    let title: String
    let subtitle: String
    let examples: [GalleryExample]
    let showsSection: Bool
    var webURL: URL? = nil
    var webTitle = "KaTeX documentation"

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                header
                ForEach(Array(examples.enumerated()), id: \.element.id) { index, example in
                    if let heading = heading(at: index) {
                        Text(heading).font(.title3.weight(.semibold)).padding(.top, 10)
                    }
                    ExampleCard(model: model, example: example)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(title)
        #if os(macOS)
        .navigationSubtitle(subtitle)
        #endif
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(subtitle).foregroundStyle(.secondary).fixedSize()
                Spacer()
                webLink.fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(subtitle).foregroundStyle(.secondary)
                webLink
            }
        }
    }

    @ViewBuilder private var webLink: some View {
        if let webURL {
            Link(destination: webURL) { Label(webTitle, systemImage: "safari") }
                .font(.callout)
                .buttonStyle(.glass)
        }
    }

    /// A subsection title, or in a search the section, before the first example under it.
    private func heading(at index: Int) -> String? {
        let example = examples[index]
        let title = showsSection ? example.section : example.group
        guard !title.isEmpty else { return nil }
        if index > 0 {
            let previous = examples[index - 1]
            if (showsSection ? previous.section : previous.group) == title { return nil }
        }
        return title
    }
}
