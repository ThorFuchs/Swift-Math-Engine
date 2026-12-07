/// Exact registered KaTeX extensible-arrow spellings.
public enum StretchArrowCommand: String, Codable, Hashable, Sendable, CaseIterable {
    case right = "\\xrightarrow"
    case left = "\\xleftarrow"
    case doubleLeft = "\\xLeftarrow"
    case doubleRight = "\\xRightarrow"
    case both = "\\xleftrightarrow"
    case doubleBoth = "\\xLeftrightarrow"
    case hookLeft = "\\xhookleftarrow"
    case hookRight = "\\xhookrightarrow"
    case twoHeadLeft = "\\xtwoheadleftarrow"
    case twoHeadRight = "\\xtwoheadrightarrow"
    case harpoonLeftUp = "\\xleftharpoonup"
    case harpoonRightUp = "\\xrightharpoonup"
    case harpoonLeftDown = "\\xleftharpoondown"
    case harpoonRightDown = "\\xrightharpoondown"
    case harpoonsLeftRight = "\\xleftrightharpoons"
    case harpoonsRightLeft = "\\xrightleftharpoons"
    case toFrom = "\\xtofrom"
    case mapsto = "\\xmapsto"
    case longEqual = "\\xlongequal"
    case rightLeftArrows = "\\xrightleftarrows"
    case rightEquilibrium = "\\xrightequilibrium"
    case leftEquilibrium = "\\xleftequilibrium"
    public var scalar: String {
        switch self {
        case .right: "→"
        case .left: "←"
        case .doubleLeft: "⇐"
        case .doubleRight: "⇒"
        case .both: "↔"
        case .doubleBoth: "⇔"
        case .hookLeft: "↩"
        case .hookRight: "↪"
        case .twoHeadLeft: "↞"
        case .twoHeadRight: "↠"
        case .harpoonLeftUp: "↼"
        case .harpoonRightUp: "⇀"
        case .harpoonLeftDown: "↽"
        case .harpoonRightDown: "⇁"
        case .harpoonsLeftRight: "⇋"
        case .harpoonsRightLeft: "⇌"
        case .toFrom: "⇄"
        case .mapsto: "↦"
        case .longEqual: "="
        case .rightLeftArrows: "⇄"
        case .rightEquilibrium: "⇌"
        case .leftEquilibrium: "⇋"
        }
    }
}

public struct StretchArrowIntent: Codable, Hashable, Sendable {
    public let command: StretchArrowCommand
    public let hasLower: Bool
    public init(command: StretchArrowCommand, hasLower: Bool) {
        self.command = command; self.hasLower = hasLower
    }
}
