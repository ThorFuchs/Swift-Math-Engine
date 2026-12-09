import SwiftMathModel

/// Local style state. All font sizes remain relative to the request's nominal
/// size; fraction transitions and side-script transitions are distinct.
struct OpenTypeStyle {
    let math: MathStyle
    let cramped: Bool
    var next: MathStyle { math == .display || math == .text ? .script : .scriptScript }
    var upper: Self { .init(math:next,cramped:cramped) }
    var lower: Self { .init(math:next,cramped:true) }
    var small: Bool { math == .script || math == .scriptScript }

    func fraction(_ forced: FractionStyle) -> Self {
        switch forced {
        case .inherited: self
        case .display: .init(math:.display,cramped:false)
        case .text: .init(math:.text,cramped:false)
        }
    }
    func generalizedFraction(_ forced: FeatureFractionStyle) -> Self {
        switch forced {
        case .inherited: self
        case .display: .init(math:.display,cramped:false)
        case .text: .init(math:.text,cramped:false)
        case .script: .init(math:.script,cramped:false)
        case .scriptScript: .init(math:.scriptScript,cramped:false)
        }
    }
    private var fractionChild: MathStyle {
        switch math {
        case .display: .text
        case .text: .script
        case .script, .scriptScript: .scriptScript
        }
    }
    var numerator: Self { .init(math:fractionChild,cramped:cramped) }
    var denominator: Self { .init(math:fractionChild,cramped:true) }
}
