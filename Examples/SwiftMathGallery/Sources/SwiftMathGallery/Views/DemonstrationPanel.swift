import SwiftUI

/// The demonstration of an example that draws no ink by itself, such as
/// `\quad` or `\def\hail{Hi!}`: a small formula that uses the command, beside
/// the same formula without it, and a sentence on what to look for. It sits
/// below the card's own source, which it never changes; "Try example" opens
/// it in the playground.
struct DemonstrationPanel: View {
    @Bindable var model: GalleryModel
    let demonstration: Demonstration

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ForEach(model.fonts) { font in
                comparison(font)
            }
            Text(demonstration.explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("A dashed outline is the box of the formula inside it.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Demonstration of \(demonstration.command)")
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                badge
                source.fixedSize()
                Spacer(minLength: 8)
                tryButton
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    badge
                    Spacer(minLength: 8)
                    tryButton
                }
                source
            }
        }
    }

    private var badge: some View {
        Label("Demonstration", systemImage: "lightbulb")
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .glassEffect(.regular.tint(Color.yellow.opacity(0.25)), in: .capsule)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var source: some View {
        Text(demonstration.source)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .textSelection(.enabled)
            .accessibilityLabel("Demonstration source: \(demonstration.source)")
    }

    private var tryButton: some View {
        Button("Try example", systemImage: "play") {
            withAnimation(.smooth) {
                model.openInPlayground(demonstration.source, display: demonstration.display)
            }
        }
        .buttonStyle(.glass)
        .fixedSize()
        .help("Open this demonstration in the playground; the card's source stays as it is")
        .accessibilityHint("Opens the demonstration in the playground. The card's own source stays as it is.")
    }

    /// The demonstration beside its control, drawn by one font.
    private func comparison(_ font: GalleryFont) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.compare {
                Text(font.title)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .glassEffect(.regular.tint(font.tint.opacity(0.25)), in: .capsule)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) { columns(font) }
                VStack(alignment: .leading, spacing: 10) { columns(font) }
            }
        }
    }

    @ViewBuilder private func columns(_ font: GalleryFont) -> some View {
        column(demonstration.title, demonstration.source, font, primary: true)
        column(demonstration.controlTitle, demonstration.control, font, primary: false)
    }

    private func column(_ title: String, _ source: String, _ font: GalleryFont, primary: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(primary ? .semibold : .regular))
                .foregroundStyle(primary ? HierarchicalShapeStyle.primary : HierarchicalShapeStyle.secondary)
            FormulaView(key: FormulaKey(source: source, display: demonstration.display, font: font,
                                        pointSize: model.pointSize),
                        store: model.store)
                .overlay {
                    Rectangle()
                        .strokeBorder(Color.accentColor.opacity(primary ? 0.55 : 0.3),
                                      style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
        }
        .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(source)")
    }
}
