import SwiftUI

/// The gallery's front page: famous formulas on Liquid Glass over a slowly
/// moving gradient, what SwiftMath covers, and the ways into the gallery.
struct HomeView: View {
    @Bindable var model: GalleryModel
    @State private var showcase = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                stats
                tiles
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background { AuroraBackground().ignoresSafeArea() }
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

    private var hero: some View {
        let item = Showcase.all[showcase]
        return VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text("SwiftMath")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                Text("KaTeX \(model.catalogue.katexVersion.isEmpty ? "0.19.1" : model.catalogue.katexVersion), drawn natively in Swift.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 14) {
                FittedFormula(key: FormulaKey(source: item.source, display: true, font: model.font, pointSize: 30),
                              store: model.store)
                    .id(item.source)
                    .transition(.blurReplace)
                HStack(spacing: 14) {
                    Text(item.title)
                        .font(.headline)
                        .contentTransition(.opacity)
                    Spacer()
                    pager
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: .rect(cornerRadius: 32))
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button("Open in Playground", systemImage: "pencil.and.scribble") {
                        model.openInPlayground(item.source, display: true)
                    }
                    .buttonStyle(.glassProminent)
                    Button("Next", systemImage: "arrow.forward") { advance(1) }
                        .buttonStyle(.glass)
                }
                .controlSize(.large)
            }
        }
    }

    private var pager: some View {
        HStack(spacing: 6) {
            ForEach(Showcase.all.indices, id: \.self) { index in
                Circle()
                    .fill(index == showcase ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.4)))
                    .frame(width: 7, height: 7)
                    .onTapGesture { withAnimation(.smooth) { showcase = index } }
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
        withAnimation(.smooth(duration: 0.6)) {
            showcase = (showcase + step + Showcase.all.count) % Showcase.all.count
        }
    }

    private var stats: some View {
        GlassEffectContainer(spacing: 14) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                Stat(value: "\(model.catalogue.exampleCount)", label: "documented examples", symbol: "books.vertical")
                Stat(value: "3", label: "math fonts", symbol: "cpu")
                Stat(value: "4", label: "export formats", symbol: "square.and.arrow.up.on.square")
                Stat(value: "\(model.catalogue.pages.reduce(0) { $0 + $1.sections.count })", label: "sections", symbol: "list.bullet.rectangle")
            }
        }
    }

    private var tiles: some View {
        GlassEffectContainer(spacing: 16) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16)], spacing: 16) {
                Tile(title: "Playground", symbol: "pencil.and.scribble", tint: .orange,
                     text: "Type TeX and watch it drawn as you type, with errors marked in the source.") {
                    model.selection = .playground
                }
                Tile(title: "Compare fonts", symbol: "rectangle.split.3x1", tint: .purple,
                     text: "KaTeX fonts, STIX Two and IBM Plex, side by side, on every example.") {
                    model.compare = true
                    model.selection = .section(page: "functions", index: 0)
                }
                ForEach(model.catalogue.pages) { page in
                    Tile(title: page.title, symbol: page.id == "table" ? "tablecells" : "function", tint: page.id == "table" ? .teal : .blue,
                         text: "\(page.sections.reduce(0) { $0 + $1.count }) examples in \(page.sections.count) sections, as on katex.org.") {
                        model.selection = .section(page: page.id, index: 0)
                    }
                }
                Tile(title: "Inspector", symbol: "sidebar.trailing", tint: .green,
                     text: "Pick any formula to see its size, its metrics, its render time per font and its MathML.") {
                    model.showsInspector = true
                }
            }
        }
    }
}

/// One number on glass.
private struct Stat: View {
    let value: String
    let label: String
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.title2.weight(.semibold)).monospacedDigit()
                Text(label).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

/// A way into the gallery: an interactive glass card.
private struct Tile: View {
    let title: String
    let symbol: String
    let tint: Color
    let text: String
    let action: () -> Void
    @State private var bounce = false

    var body: some View {
        Button {
            bounce.toggle()
            withAnimation(.smooth) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
                    .symbolEffect(.bounce, value: bounce)
                Text(title).font(.title3.weight(.semibold))
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .padding(20)
            .contentShape(.rect(cornerRadius: 26))
            .glassEffect(.regular.tint(tint.opacity(0.12)).interactive(), in: .rect(cornerRadius: 26))
        }
        .buttonStyle(.plain)
    }
}

/// A slowly drifting mesh gradient that gives the glass something to refract.
struct AuroraBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            MeshGradient(width: 3, height: 3, points: Self.points(at: context.date), colors: colors)
        }
    }

    /// The corners stay put; the edges and the centre drift on slow, unrelated cycles.
    private static func points(at date: Date) -> [SIMD2<Float>] {
        let t = Float(date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
        let top = SIMD2<Float>(0.5 + 0.2 * sin(t * 0.23), 0)
        let left = SIMD2<Float>(0, 0.5 + 0.2 * cos(t * 0.19))
        let centre = SIMD2<Float>(0.5 + 0.18 * sin(t * 0.31), 0.5 + 0.18 * cos(t * 0.27))
        let right = SIMD2<Float>(1, 0.5 + 0.2 * sin(t * 0.21))
        let bottom = SIMD2<Float>(0.5 + 0.2 * cos(t * 0.17), 1)
        return [SIMD2(0, 0), top, SIMD2(1, 0), left, centre, right, SIMD2(0, 1), bottom, SIMD2(1, 1)]
    }

    private var colors: [Color] {
        let palette: [Color] = [.indigo, .blue, .teal, .purple, .pink, .cyan, .mint, .orange, .indigo]
        return palette.map { $0.opacity(colorScheme == .dark ? 0.55 : 0.35) }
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
        Item(title: "A continued fraction",
             source: #"\phi = 1 + \cfrac{1}{1 + \cfrac{1}{1 + \cfrac{1}{1 + \cdots}}}"#),
        Item(title: "Cases",
             source: #"|x| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}"#),
    ]
}
