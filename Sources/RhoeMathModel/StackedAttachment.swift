/// A source-level upper or lower mathematical attachment. Geometry is resolved
/// by the selected physical layout; the command does not own a renderer.
public enum StackedAttachmentCommand: String, Codable, Hashable, Sendable {
    case overset = "\\overset"
    case underset = "\\underset"
    case stackrel = "\\stackrel"
}

public struct StackedAttachmentIntent: Codable, Hashable, Sendable {
    public let command: StackedAttachmentCommand
    public let atomClass: AtomClass
    public init(command: StackedAttachmentCommand, atomClass: AtomClass) {
        self.command = command; self.atomClass = atomClass
    }
}
