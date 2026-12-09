import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFixtureKit

@Test func e19BlankEligibilityRejectsLostRuleCounterexampleUsingActualSourceSemantics() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let compiler = TeXCompiler(registry:registry)
    let cases: [(String,Bool)] = [
        (#"\left.\right."#,true), (#"\left.\frac{}{}\right."#,true),
        (#"\left.\frac{\left.\right.}{}\right."#,false),
        (#"\left.x\right."#,false), (#"\left(\right)"#,false)]
    for (index,item) in cases.enumerated() {
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"E19.blank.\(index)",revision:1),
            text:item.0,profile:.katex019)),registry:registry.identity,mode:.inline)
        guard case .compiled(let doc) = try compiler.compile(request) else { Issue.record("Source did not compile");continue }
        let p = try OpenTypeSemanticProjector().project(doc,profile:.openTypeO3)
        #expect(try OpenTypeEmptyPaintEligibility.permits(p) == item.1)
    }
}
