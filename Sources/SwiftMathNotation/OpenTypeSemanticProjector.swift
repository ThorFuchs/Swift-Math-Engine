import SwiftMathModel

/// A source/semantic boundary failure, before any font lookup or partial layout.
package struct OpenTypeProjectionFailure: Error, Equatable, Sendable {
    package let code: Diagnostic.Code
    package let nodeID: NodeID?
    package let message: String

    package init(code: Diagnostic.Code, nodeID: NodeID? = nil, message: String) {
        self.code = code; self.nodeID = nodeID; self.message = message
    }
}

/// Projection of existing logical notation onto the selected OpenType semantic
/// map. This never reads TeX, compatibility glyph encodings, fonts, cmap tables
/// or geometry.
package struct OpenTypeSemanticProjector: Sendable {
    package init() {}

    package func projectMacro(_ compilation: AuthenticatedMacroCompilation) throws -> OpenTypeSemanticProjection {
        try projectEveryday(compilation.notation, profile: compilation.request.selection.openTypeProfile)
    }

    /// The W24 envelope and the structural profiles share the everyday
    /// projection; physical accent and decoration roles do not change the
    /// retained logical document.
    package func project(_ document: ValidatedNotationDocument, profile: LayoutProfile) throws -> OpenTypeSemanticProjection {
        try projectEveryday(document, profile: profile)
    }

    /// Recompute semantic meaning at a trust boundary. Model validation proves
    /// shape/coverage; it cannot prove that an arbitrary valid scalar is the
    /// correct projection of its retained logical atom.
    @discardableResult
    package func validate(_ projection: OpenTypeSemanticProjection) throws -> OpenTypeSemanticProjection {
        try validateEveryday(projection)
    }
}
