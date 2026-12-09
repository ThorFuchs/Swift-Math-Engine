import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func ordinaryASCIICandidateChecksAllScalarsAndFocusedSourceCoreRules() throws {
    let candidate = try ASCIICoverage.candidate()
    for mode in [MathMode.inline, .display] {
        for probe in ASCIICoverage.probes { _ = try ASCIICoverage.check(probe, registry: candidate, mode: mode) }
    }
}

@Test func ordinaryASCIIContextChecksSourceCoreWithoutAdvancingE05() throws {
    let ascii = try RegistrySnapshot.ordinaryASCII()
    #expect(ascii.identity.revision == "E06.ordinary-ascii.v1")
    #expect(ascii.identity.digest.hex == "153637c3d02575521cf851fdb55ae62f48bca8975f825cc0908dbb52d26de0a3")
    #expect(try RegistrySnapshot.selected().identity.revision == "E05.six-symbols.v1")
    #expect(try RegistrySnapshot.selected().identity.digest.hex == "b08902320b93f1f4376ba7c0406fcb785e3aad116bef8a586e45ca796122c298")
    for mode in [MathMode.inline, .display] {
        for probe in ASCIICoverage.probes { _ = try ASCIICoverage.check(probe, registry: ascii, mode: mode) }
    }
}

@Test func ASCIIInjectionKeepsSyntaxUnsupportedAndCrossRegistryControlsDistinct() throws {
    let candidate = try ASCIICoverage.candidate(), ascii = try RegistrySnapshot.ordinaryASCII()
    for registry in [candidate, ascii] {
        for (id, code) in [("g15-f09", Diagnostic.Code.invalidSyntax), ("g15-f01", .unsupportedFeature)] {
            guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(RegistryCoverage.request(id, registry: registry)) else {
                Issue.record("ASCII canonical control unexpectedly compiled: \(id)"); continue
            }
            #expect(errors.first?.code == code)
        }
        let probe = (id: "scalar-Q", source: "Q")
        let (request, notation, _, _) = try ASCIICoverage.check(probe, registry: registry, mode: .display)
        for historical in [try RegistrySnapshot.firstSlice(), try RegistrySnapshot.selected()] {
            guard case .rejected(let errors) = try TeXCompiler(registry: historical).compile(request) else {
                Issue.record("Cross-registry ASCII request compiled"); continue
            }
            #expect(errors.first?.code == .resourceMismatch)
            guard case .unsupported(let errors) = try CoreExporter(registry: historical).export(notation, target: .candidate2025) else {
                Issue.record("Cross-registry ASCII notation exported"); continue
            }
            #expect(errors.first?.code == .resourceMismatch)
            let oldRequest = try ASCIICoverage.request(id: "old-Q", source: "Q", registry: historical, mode: .display)
            guard case .rejected(let oldErrors) = try TeXCompiler(registry: historical).compile(oldRequest) else {
                Issue.record("Historical ASCII coverage broadened"); continue
            }
            #expect(oldErrors.first?.code == .unsupportedFeature)
        }
    }
}
