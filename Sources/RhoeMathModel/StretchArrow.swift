/// Source-level direction for the shared, horizontally stretched labelled arrow.
public enum StretchArrowCommand: String, Codable, Hashable, Sendable {
    case right = "\\xrightarrow"
    case left = "\\xleftarrow"
    public var scalar: String { self == .right ? "→" : "←" }
}

public struct StretchArrowIntent: Codable, Hashable, Sendable {
    public let command: StretchArrowCommand
    public let hasLower: Bool
    public init(command: StretchArrowCommand, hasLower: Bool) {
        self.command = command; self.hasLower = hasLower
    }
}
