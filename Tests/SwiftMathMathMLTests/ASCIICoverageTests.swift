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


