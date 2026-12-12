import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func injectedSixSymbolsMatchEnumeratedArithmeticScriptsAndIndexedCore() throws {
    let candidate = try RegistryCoverage.candidate()
    for id in ["g00-f02", "g00-f04", "g04-f07", "g00-f03", "g00-f05"] {
        _ = try RegistryCoverage.check(id, registry: candidate)
    }
}

@Test func candidateInjectionPreservesHistoricalRejectionsAndRegistryGuards() throws {
    let candidate = try RegistryCoverage.candidate()
    let historical = try RegistrySnapshot.firstSlice()
    for id in ["g00-f02", "g00-f04", "g04-f07"] {
        guard case .rejected(let errors) = try TeXCompiler(registry: .firstSlice()).compile(RegistryCoverage.request(id, registry: historical)) else {
            Issue.record("Historical default broadened: \(id)"); continue
        }
        #expect(errors.first?.code == .unsupportedFeature)
    }
    for (id, code) in [("g15-f09", Diagnostic.Code.invalidSyntax), ("g15-f01", .unsupportedFeature)] {
        guard case .rejected(let errors) = try TeXCompiler(registry: candidate).compile(RegistryCoverage.request(id, registry: candidate)) else {
            Issue.record("Wrong candidate exclusion: \(id)"); continue
        }
        #expect(errors.first?.code == code)
    }
    let (input, notation, _) = try RegistryCoverage.check("g00-f02", registry: candidate)
    guard case .rejected(let errors) = try TeXCompiler(registry: historical).compile(input) else {
        Issue.record("Cross-registry compile succeeded"); return
    }
    #expect(errors.first?.code == .resourceMismatch)
    guard case .unsupported(let errors) = try CoreExporter(registry: historical).export(notation, target: .candidate2025) else {
        Issue.record("Cross-registry Core succeeded"); return
    }
    #expect(errors.first?.code == .resourceMismatch)
}


