/// The macro source grammar. Since ADR 0001 there is one, `latest`: it
/// accepts what the frozen sharedV15 selection accepted and grows with the
/// package. It keeps the sharedV15 layout profiles.
package enum MacroSelection: String, Codable, Hashable, Sendable {
    case latest = "SM.macro.latest"
    package var compilerProducer: String { MacroCompilationContract.latestCompilerProducer }
    package var notationSchemaVersion: Int { MacroCompilationContract.latestNotationSchemaVersion }
    package var kaTeXProfile: LayoutProfile { .rhoeTeXMacroSharedV15 }
    package var openTypeProfile: LayoutProfile { .openTypeMacroSharedV15 }
}

package enum MacroCompilationContract {
    package static let pin = "8000fbd4e29cca2c0cb1e88b745af3ed2f436b66"
    /// The evolving grammar. Its producer and schema stay stable across
    /// releases; the registry digest pins what a release accepts.
    package static let latestCompilerProducer = "SM.TeX.macro.latest"
    package static let latestNotationSchemaVersion = 36
    /// Whether a producer is the one macro grammar's.
    package static func isLatest(_ producer: String) -> Bool { producer == latestCompilerProducer }
    package static func isLatest(_ producer: NotationProducer) -> Bool {
        producer == .compatibilityCompiler(revision: latestCompilerProducer)
    }
}
