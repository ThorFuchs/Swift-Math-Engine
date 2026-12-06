import SwiftUI
import RhoeMathModel
import RhoeMathQuartz

/// Consumes the released native outcome; rendering never changes that outcome.
/// L/E create an artifact only for the exact laid-out result they present.
public struct MathFormulaView: View {
    public let outcome: NativeOutcome
    public let artifact: QuartzPDFArtifact?
    public let accessibilityDescription: String
    public let drawDiagnostics: [Diagnostic]

    public init(outcome: NativeOutcome, artifact: QuartzPDFArtifact? = nil,
                accessibilityDescription: String, drawDiagnostics: [Diagnostic] = []) throws {
        if let artifact {
            guard case .laidOut(let layout) = outcome, layout.displayList == artifact.receipt.displayList,
                  !drawDiagnostics.contains(where: { $0.severity == .error }) else {
                throw ContractError.invalid("Native view artifact belongs to a different or failed result")
            }
        }
        self.outcome = outcome; self.artifact = artifact
        self.accessibilityDescription = accessibilityDescription
        self.drawDiagnostics = drawDiagnostics
    }

    /// Drawing availability only; never a source/layout/comparison verdict.
    public var drawingCapability: CapabilityState {
        if artifact != nil { return .supported }
        switch outcome {
        case .notImplemented, .unavailable: return .notImplemented
        case .unsupported: return .unsupported
        case .rejected, .failed, .laidOut: return .unverified
        }
    }

    public var diagnostics: [Diagnostic] {
        let native: [Diagnostic]
        switch outcome {
        case .unavailable(let d), .unsupported(let d), .rejected(let d), .failed(let d): native = d
        case .notImplemented, .laidOut: native = []
        }
        return native + drawDiagnostics
    }

    public var body: some View {
        if let artifact {
            MathDisplayListView(artifact: artifact, accessibilityDescription: accessibilityDescription)
        } else {
            if #available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *) {
                ContentUnavailableView {
                    Label(status, systemImage: "function")
                } description: {
                    Text(diagnostics.map(\.message).joined(separator: "\n"))
                }
            } else {
                VStack(spacing: 8) {
                    Label(status, systemImage: "function").font(.headline)
                    Text(diagnostics.map(\.message).joined(separator: "\n"))
                        .font(.subheadline)
                }
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var status: String {
        if drawDiagnostics.contains(where: { $0.severity == .error }) { return "Native drawing failed" }
        switch outcome {
        case .notImplemented, .unavailable: return "Native output unavailable"
        case .unsupported: return "Native output unsupported"
        case .rejected: return "Native request rejected"
        case .failed: return "Native output failed"
        case .laidOut: return "Native drawing unavailable"
        }
    }
}
