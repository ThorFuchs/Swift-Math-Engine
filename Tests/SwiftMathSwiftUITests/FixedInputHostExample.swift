import SwiftMathContractFixtures
import SwiftMathNativeContractFixtures
import SwiftMathQuartz
import SwiftMathSwiftUI

/// Test-only manual specimen. Do not copy these fixture imports into a production host.
enum D02FixedInputHostExample {
    /// The caller creates, uses and closes this fixture owner on its creating thread.
    static func glyphRulePDF(owner: PinnedKaTeXFontFixture) throws -> QuartzPDFArtifact {
        try QuartzRenderer.pdf(ContractFixtures.glyphRuleDisplayList(), fonts: owner)
    }

    /// May be constructed after the caller closes the fixture owner; only Data travels.
    @MainActor
    static func view(artifact: QuartzPDFArtifact) -> MathDisplayListView {
        MathDisplayListView(artifact: artifact,
            accessibilityDescription: "Manual glyph and rule drawing specimen")
    }
}
