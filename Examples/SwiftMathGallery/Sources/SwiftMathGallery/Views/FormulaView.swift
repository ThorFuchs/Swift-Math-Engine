import SwiftUI
import SwiftMathSwiftUI

/// One formula drawn by one font, rendered in the background and kept.
struct FormulaView: View {
    let key: FormulaKey
    let store: FormulaStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            switch store.state(key) {
            case .rendered(let formula):
                let dark = colorScheme == .dark ? formula.dark : nil
                RenderedFormulaView(dark ?? formula.light, accessibilityLabel: key.source,
                                    tintsWithPrimary: formula.dark == nil)
            case .failed(let failure):
                FailureLabel(failure: failure)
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

/// Why a formula did not draw, in red.
struct FailureLabel: View {
    let failure: DrawingFailure

    var body: some View {
        Label(failure.message, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(.red)
            .lineLimit(3)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
