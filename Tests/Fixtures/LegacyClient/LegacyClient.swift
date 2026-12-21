// Client code written against the public API of 1.0. Scripts/CI/platform-floor-client.sh
// compiles it unchanged against this checkout, on Linux and macOS.
//
// The switches are exhaustive and have no `default`, as a client may write
// them. A new case in one of these enums breaks such a client, so the
// compiler stops it here: within 1.x, add information in a new type or
// property instead, and leave this file unchanged.
import SwiftMathNative
import SwiftMathTypst
import SwiftMathLanguageService

public func legacyClientComponent(_ value: Diagnostic.Component) -> String {
    switch value {
    case .source, .notation, .resources, .layout, .drawing, .mathML, .typst: "component"
    }
}

public func legacyClientCode(_ value: Diagnostic.Code) -> String {
    switch value {
    case .invalidSyntax, .invalidNotation, .unsupportedFeature, .missingGlyph, .malformedFont,
         .resourceMismatch, .resourceExhausted, .fidelityLoss, .cancelled: "code"
    }
}

public func legacyClientSeverity(_ value: Diagnostic.Severity) -> String {
    switch value {
    case .error, .warning, .note: "severity"
    }
}

public func legacyClientStage(_ value: FormulaFailure.Stage) -> String {
    switch value {
    case .request, .source, .resources, .layout, .export, .drawing, .output, .cancelled: "stage"
    }
}

public func legacyClientFont(_ font: MathFont, _ mode: MathMode, _ fallback: TextFallback, _ face: TextFace) -> String {
    switch font {
    case .kaTeXFonts, .stixTwo, .ibmPlex: break
    }
    switch mode {
    case .inline, .display: break
    }
    switch fallback {
    case .systemFonts, .disabled: break
    }
    switch face {
    case .regular, .bold, .italic, .boldItalic: break
    }
    return "font"
}

public func legacyClientTypst(_ fidelity: TypstDocument.Fidelity, _ policy: TypstExportPolicy, _ preset: TypstFontPreset) -> String {
    switch fidelity {
    case .exact, .approximate: break
    }
    switch policy {
    case .approximate, .strict: break
    }
    switch preset {
    case .computerModern, .stix, .ibmPlex: break
    }
    return "typst"
}

public func legacyClientEditor(_ command: MathLanguageService.Command.Kind, _ problem: MathLanguageService.Problem.Severity,
                               _ suggestion: MathLanguageService.Suggestion.Kind, _ token: MathLanguageService.Token.Kind) -> String {
    switch command {
    case .function, .macro, .symbol, .unsupported: break
    }
    switch problem {
    case .error, .warning, .information: break
    }
    switch suggestion {
    case .command, .environment: break
    }
    switch token {
    case .alignment, .bracket, .comment, .delimiter, .environment, .function, .largeOperator, .number, .operator,
         .parameter, .script, .symbol, .text, .unknown, .variable: break
    }
    return "editor"
}
