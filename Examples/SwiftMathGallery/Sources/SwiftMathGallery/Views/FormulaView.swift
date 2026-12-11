import SwiftUI
import SwiftMathSwiftUI

/// One formula drawn by one engine, rendered in the background and kept.
struct FormulaView: View {
    let key: FormulaKey
    let store: FormulaStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            switch store.state(key) {
            case .rendered(let formula):
                let dark = colorScheme == .dark ? formula.dark : nil
                MathDisplayListView(artifact: dark ?? formula.light, accessibilityDescription: key.source,
                                    tintsWithPrimary: formula.dark == nil)
            case .failed(let failure):
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .lineLimit(3)
                    .textSelection(.enabled)
            case nil:
                ProgressView().controlSize(.small)
                    .frame(minHeight: key.pointSize * 1.4)
            }
        }
        .task(id: key) { await store.load(key) }
    }
}

/// A formula that scrolls sideways when it is wider than its place.
struct FittedFormula: View {
    let key: FormulaKey
    let store: FormulaStore

    var body: some View {
        ViewThatFits(in: .horizontal) {
            FormulaView(key: key, store: store)
            ScrollView(.horizontal) {
                FormulaView(key: key, store: store).padding(.bottom, 6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: key.pointSize * 1.6)
    }
}
