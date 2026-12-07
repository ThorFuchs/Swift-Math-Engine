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
    @Environment(\.colorScheme) private var colorScheme
    private let artifact: QuartzPDFArtifact?
    private let darkArtifact: QuartzPDFArtifact?
    private let description: String
    private let failure: String?

    public init(expression: CompiledMath, options: MathViewOptions = .init()) {
        description = options.accessibilityDescription
        let resolved: (light: QuartzPDFArtifact?, dark: QuartzPDFArtifact?, failure: String?)
        do {
            let results = try MathEngine().nativeResults(expression, options: options.layout, outputs: [.pdf])
            let light = results.first?.nativePDF
            let foreground = options.layout.foreground
            let usesDefaultBlack = foreground.red == 0 && foreground.green == 0 && foreground.blue == 0 && foreground.alpha == 1
            let sourcePaint = light?.receipt.displayList.operations.contains { if case .setFillColor = $0 { true } else { false } } ?? false
            let darkArtifact: QuartzPDFArtifact?
            if sourcePaint && usesDefaultBlack {
                var dark = options.layout
                dark.foreground = MathColor(red: 1, green: 1, blue: 1)
                darkArtifact = try MathEngine().nativeResults(expression, options: dark, outputs: [.pdf]).first?.nativePDF
            } else { darkArtifact = light }
            resolved = (light, darkArtifact, light == nil ? "Native output unavailable" : nil)
        } catch { resolved = (nil, nil, "Mathematical rendering unavailable") }
        artifact = resolved.light; darkArtifact = resolved.dark; failure = resolved.failure
    }

    public var body: some View {
        if let artifact = colorScheme == .dark ? darkArtifact : artifact {
            MathDisplayListView(artifact: artifact, accessibilityDescription: description)
        } else {
            Text(failure ?? "Native output unavailable").accessibilityLabel(Text(description))
        }
    }
}
