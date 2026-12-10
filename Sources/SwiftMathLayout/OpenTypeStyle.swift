import SwiftMathModel

/// Local style state. All font sizes remain relative to the request's nominal
/// size; fraction transitions and side-script transitions are distinct.
struct OpenTypeStyle {
    let math: MathStyle
    let cramped: Bool
    /// The KaTeX text size from a sizing command; every derived style keeps it.
    var size: MathSize = .normalsize
    var next: MathStyle { math == .display || math == .text ? .script : .scriptScript }
    var upper: Self { .init(math:next,cramped:cramped,size:size) }
    var lower: Self { .init(math:next,cramped:true,size:size) }
    var small: Bool { math == .script || math == .scriptScript }

    func fraction(_ forced: FractionStyle) -> Self {
        switch forced {
        case .inherited: self
        case .display: .init(math:.display,cramped:false,size:size)
        case .text: .init(math:.text,cramped:false,size:size)
        }
    }
    func generalizedFraction(_ forced: FeatureFractionStyle) -> Self {
        switch forced {
        case .inherited: self
        case .display: .init(math:.display,cramped:false,size:size)
        case .text: .init(math:.text,cramped:false,size:size)
        case .script: .init(math:.script,cramped:false,size:size)
        case .scriptScript: .init(math:.scriptScript,cramped:false,size:size)
        }
    }
    private var fractionChild: MathStyle {
        switch math {
        case .display: .text
        case .text: .script
        case .script, .scriptScript: .scriptScript
        }
    }
    /// A sizing command lifts script styles to text; display and cramping stay.
    func sized(_ value: MathSize) -> Self { .init(math:small ? .text : math,cramped:cramped,size:value) }
    func explicit(_ value: MathStyle) -> Self { .init(math:value,cramped:false,size:size) }
    var numerator: Self { .init(math:fractionChild,cramped:cramped,size:size) }
    var denominator: Self { .init(math:fractionChild,cramped:true,size:size) }
}
