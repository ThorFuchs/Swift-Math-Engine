import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

/// Composes the existing compiler and exporter without changing their authority.
package struct StructuralEngine {
    private let compiler: TeXCompiler
    private let exporter: CoreExporter

    package init(registry: RegistrySnapshot, middleSpacing: CoreMiddleSpacing = .legacyRelations,
                presentationPolicy: CorePresentationPolicy = .released) {
        compiler = TeXCompiler(registry: registry)
        exporter = CoreExporter(registry: registry, middleSpacing: middleSpacing, presentationPolicy: presentationPolicy)
    }

    package func compile(_ request: CompileRequest) throws -> CompileOutcome {
        try compiler.compile(request)
    }

    package func compileMacro(_ request: MacroCompileRequest) throws -> MacroCompileOutcome {
        try compiler.compileMacro(request)
    }

    package func export(_ document: ValidatedNotationDocument, target: CoreTarget) throws -> CoreExportOutcome {
        try exporter.export(document, target: target)
    }

    package func exportMacro(_ compilation: AuthenticatedMacroCompilation, target: CoreTarget = .presentationW23) throws -> CoreExportOutcome {
        try exporter.exportMacro(compilation, target: target)
    }
}
