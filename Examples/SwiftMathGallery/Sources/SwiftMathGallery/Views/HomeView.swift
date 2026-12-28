import SwiftUI

/// Home shares the documentation site's violet identity and keeps the formula central.
struct HomeView: View {
    @Bindable var model: GalleryModel
    @State private var showcase = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var accent: Color {
        // Docs/Site/site.css, --accent in light and dark appearances.
        scheme == .dark ? Color(red: 185/255, green: 173/255, blue: 248/255)
                        : Color(red: 81/255, green: 64/255, blue: 150/255)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                masthead
                hero
                stats
                tiles
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .tint(accent)
        .navigationTitle("Home")
        .task(id: reduceMotion) {
            // A screenshot shows the first formula, not one halfway to the next.
            guard !reduceMotion, GalleryScene.launch == nil else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.9)) { showcase = (showcase + 1) % Showcase.all.count }
            }
        }
    }

    private var masthead: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                mark
                heading(.leading).fixedSize()
                Spacer(minLength: 0)
                links.fixedSize()
            }
            VStack(spacing: 12) {
                mark
                heading(.center).multilineTextAlignment(.center)
                links
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var mark: some View {
        Image("EngineMark", bundle: .module)
            .resizable()
            .frame(width: 68, height: 68)
            .clipShape(.rect(cornerRadius: 16, style: .continuous))
            .accessibilityHidden(true)
    }

    private func heading(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("Swift Math Engine")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Explore LaTeX formulas in three math fonts.")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { destinations }.fixedSize()
            VStack(spacing: 12) { destinations }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }

    @ViewBuilder private var destinations: some View {
        if let site = URL(string: "https://thorfuchs.github.io/Swift-Math-Engine/") {
            Link(destination: site) { Label("Documentation", systemImage: "book") }
        }
        if let repository = URL(string: "https://github.com/ThorFuchs/Swift-Math-Engine") {
            Link(destination: repository) { Label("GitHub", systemImage: "arrow.up.right.square") }
        }
    }

    private var hero: some View {
        let item = Showcase.all[showcase]
        return VStack(spacing: 16) {
            VStack(spacing: 14) {
                FittedFormula(key: FormulaKey(source: item.source, display: true, font: model.font, pointSize: 30),
                              store: model.store)
                    .frame(minHeight: 92)
                    .id(item.source)
                    .transition(.blurReplace)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(item.title).fixedSize()
                        Spacer(minLength: 12)
                        pager
                    }
                    VStack(spacing: 6) {
                        Text(item.title)
                        pager
                    }
                }
                .font(.headline)
                .contentTransition(.opacity)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            GlassEffectContainer(spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { controls(item) }.fixedSize()
                    VStack(spacing: 12) { controls(item) }
                }
                .controlSize(.large)
            }
        }
    }

    @ViewBuilder private func controls(_ item: Showcase.Item) -> some View {
        Button("Open in Playground", systemImage: "pencil.and.scribble") {
            model.openInPlayground(item.source, display: true)
        }
        .buttonStyle(.glassProminent)
        #if os(iOS)
        // The dark accent is light: iOS would write white on it.
        .foregroundStyle(scheme == .dark ? .black : .white)
        #endif
        Button("Next", systemImage: "arrow.forward") { advance(1) }
            .buttonStyle(.glass)
    }

    private var pager: some View {
        HStack(spacing: 6) {
            ForEach(Showcase.all.indices, id: \.self) { index in
                Circle()
                    .fill(index == showcase ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.4)))
                    .frame(width: 7, height: 7)
                    .onTapGesture { withAnimation(reduceMotion ? nil : .smooth) { showcase = index } }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Formula \(showcase + 1) of \(Showcase.all.count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: advance(1)
            case .decrement: advance(-1)
            @unknown default: break
            }
        }
    }

    private func advance(_ step: Int) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) {
            showcase = (showcase + step + Showcase.all.count) % Showcase.all.count
        }
    }

    private var stats: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { counts }
                .frame(minWidth: 800)
            // Wide enough for "documented" beside its symbol without a hyphen.
            LazyVGrid(columns: [GridItem(typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 160), spacing: 12)],
                      spacing: 16) {
                counts
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var counts: some View {
        Stat(value: "\(model.catalogue.exampleCount)", label: "documented examples", symbol: "books.vertical")
        Stat(value: "3", label: "math fonts", symbol: "textformat")
        Stat(value: "4", label: "export formats", symbol: "square.and.arrow.up.on.square")
        Stat(value: "\(model.catalogue.pages.reduce(0) { $0 + $1.sections.count })", label: "sections", symbol: "list.bullet.rectangle")
    }

    private func text(for page: Catalogue.Page) -> String {
        let examples = page.sections.reduce(0) { $0 + $1.count }
        if page.id == Catalogue.Page.chemistryID {
            return "Formulas, reactions and quantities with \\ce and \\pu: \(examples) explained examples."
        }
        return "\(examples) examples in \(page.sections.count) sections from KaTeX \(model.catalogue.katexVersion)."
    }

    private var tiles: some View {
        GlassEffectContainer(spacing: 16) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16)], spacing: 16) {
                Tile(title: "Playground", symbol: "pencil.and.scribble",
                     text: "Edit LaTeX with a live preview and inline diagnostics.") {
                    model.selection = .playground
                }
                Tile(title: "Compare fonts", symbol: "rectangle.split.3x1",
                     text: "See KaTeX, STIX Two and IBM Plex side by side.") {
                    model.compare = true
                    model.selection = .section(page: "functions", index: 0)
                }
                ForEach(model.catalogue.pages) { page in
                    Tile(title: page.title, symbol: page.symbol, text: text(for: page)) {
                        model.selection = .section(page: page.id, index: 0)
                    }
                }
                Tile(title: "Inspector", symbol: "sidebar.trailing",
                     text: "Examine dimensions, render times and MathML.") {
                    // With nothing picked yet, start with the formula above.
                    if model.inspected == nil {
                        let item = Showcase.all[showcase]
                        model.inspect(item.source, display: true, id: item.title)
                    } else {
                        model.showsInspector = true
                    }
                }
                if let api = URL(string: "https://thorfuchs.github.io/Swift-Math-Engine/#reference") {
                    Link(destination: api) {
                        TileLabel(title: "API reference", symbol: "chevron.left.forwardslash.chevron.right",
                                  text: "Browse the Swift modules and their documentation.")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Static information sits directly on the system background.
private struct Stat: View {
    let value: String
    let label: String
    let symbol: String
    @ScaledMetric(relativeTo: .title2) private var symbolWidth = 32

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .frame(width: symbolWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.title2.weight(.semibold)).monospacedDigit()
                Text(label).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct Tile: View {
    let title: String
    let symbol: String
    let text: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .smooth) { action() }
        } label: {
            TileLabel(title: title, symbol: symbol, text: text)
        }
        .buttonStyle(.plain)
    }
}

private struct TileLabel: View {
    let title: String
    let symbol: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(title)
            }
            .font(.title3.weight(.semibold))
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
        .padding(18)
        .contentShape(.rect(cornerRadius: 20))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
    }
}

/// Formulas that show what the font draws, for the front page.
enum Showcase {
    struct Item: Sendable {
        let title: String
        let source: String
    }

    static let all: [Item] = [
        Item(title: "The Fourier transform",
             source: #"\hat f(\xi) = \int_{-\infty}^{\infty} f(x)\,e^{-2\pi i x \xi}\,dx"#),
        Item(title: "Gauss's law",
             source: #"\oint_{\partial V} \mathbf{E}\cdot d\mathbf{A} = \frac{1}{\varepsilon_0}\iiint_V \rho\,dV"#),
        Item(title: "The Basel problem",
             source: #"\sum_{n=1}^{\infty} \frac{1}{n^2} = \frac{\pi^2}{6}"#),
        Item(title: "A determinant",
             source: #"\det\begin{pmatrix} a & b & c \\ d & e & f \\ g & h & i \end{pmatrix} = a\begin{vmatrix} e & f \\ h & i \end{vmatrix} - b\begin{vmatrix} d & f \\ g & i \end{vmatrix} + c\begin{vmatrix} d & e \\ g & h \end{vmatrix}"#),
        Item(title: "The Schrödinger equation",
             source: #"i\hbar\frac{\partial}{\partial t}\Psi(\mathbf{r},t) = \left[-\frac{\hbar^2}{2m}\nabla^2 + V(\mathbf{r},t)\right]\Psi(\mathbf{r},t)"#),
        Item(title: "A commutative diagram",
             source: #"\begin{CD} A @>f>> B \\ @VgVV @VVhV \\ C @>>k> D \end{CD}"#),
        Item(title: "A precipitation reaction",
             source: #"\ce{SO4^2- + Ba^2+ -> BaSO4 v}"#),
        Item(title: "A continued fraction",
             source: #"\phi = 1 + \cfrac{1}{1 + \cfrac{1}{1 + \cfrac{1}{1 + \cdots}}}"#),
        Item(title: "Cases",
             source: #"|x| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}"#),
    ]
}
