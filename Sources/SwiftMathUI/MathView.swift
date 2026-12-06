import SwiftUI
import SwiftMathEngine
import RhoeMathSwiftUI
import RhoeMathQuartz

public struct MathViewOptions: Sendable {
    public var layout = MathLayoutOptions()
    public var accessibilityDescription = "Mathematical expression"
    public init() {}
}

/// Renders an already compiled expression through the existing native view.
@MainActor public struct MathView: View {
    private let artifact: QuartzPDFArtifact?
    private let description: String
    private let failure: String?

    public init(expression: CompiledMath, options: MathViewOptions = .init()) {
        description = options.accessibilityDescription
        do {
            let results = try MathEngine().nativeResults(expression, options: options.layout, outputs: [.pdf])
            artifact = results.first?.nativePDF
            failure = artifact == nil ? "Native output unavailable" : nil
        } catch { artifact = nil; failure = "Mathematical rendering unavailable" }
    }

    public var body: some View {
        if let artifact {
            MathDisplayListView(artifact: artifact, accessibilityDescription: description)
        } else {
            Text(failure ?? "Native output unavailable").accessibilityLabel(Text(description))
        }
    }
}
