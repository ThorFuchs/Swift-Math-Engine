import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func w18DisplaySelectionAddsFiveAndConservesExactOldTwentyThree() throws {
    let old = try RegistrySnapshot.featuresStretchDotless(), new = try RegistrySnapshot.featuresDisplayDotless()
    #expect(TableEnvironment.legacyCases.count == 23)
    #expect(TableEnvironment.displayCases.count == 5)
    #expect(TableEnvironment.allCases == TableEnvironment.legacyCases + TableEnvironment.displayCases)
    #expect(try old.tableSelection().environments == TableEnvironment.legacyCases)
    #expect(try new.tableSelection().environments == TableEnvironment.allCases)
    #expect(try new.identity == TableContract.displaySourceRegistry)
    #expect(try new.featureSelection().tier == .stretch)
    for name in ["align", "gather", "alignat", "equation", "CD"] { #expect(new.tableEnvironment(named:name) == nil) }
    #expect(TableEnvironment.alignStar.isStarred == false)
    #expect(TableEnvironment.matrixStar.isStarred)
    #expect(TableEnvironment.displayCases.allSatisfy { $0.cellStyle == .display })
}

@Test func w18DisplayOriginalModeNameAndSelectorGuardsDoNotActivateOldFixtures() throws {
    let env = TableEnvironment.alignStar, name = "{" + env.rawValue + "}"
    let source = SourceDocument(key:.init(documentID:"E18.fixed-model-guard",revision:1), text:"\\begin" + name + "\\end" + name,profile:.katex019)
    let boundary = 6 + name.utf8.count
    let provenance = DisplayEnvironmentProvenance(beginCommand:try source.span(0..<6),beginName:try source.span(6..<boundary),
        endCommand:try source.span(boundary..<boundary+4),endName:try source.span(boundary+4..<source.text.utf8.count))
    func make(_ registry: RegistryIdentity, _ mode: MathMode, _ p: DisplayEnvironmentProvenance?) throws -> ValidatedNotationDocument {
        try .init(.init(sources:.init(primary:source),registry:registry,mode:mode,producer:.manualContractFixture(id:"E18.model-guards-only"),root:.init(rawValue:0),
            nodes:[.init(id:.init(rawValue:0),kind:.table(rows:[],intent:.init(environment:env,columnAlignments:[],displayProvenance:p)),origin:.init(spans:[try source.span(0..<source.text.utf8.count)]))],atomContractRevision:FeatureContract.revision))
    }
    let current = try RegistrySnapshot.featuresDisplayDotless().identity
    _ = try make(current,.display,provenance)
    #expect(throws:(any Error).self) { try make(current,.inline,provenance) }
    #expect(throws:(any Error).self) { try make(current,.display,nil) }
    #expect(throws:(any Error).self) { try make(RegistrySnapshot.featuresStretchDotless().identity,.display,provenance) }
    let forged = DisplayEnvironmentProvenance(beginCommand:provenance.beginCommand,beginName:provenance.beginName,endCommand:provenance.beginCommand,endName:provenance.endName)
    #expect(throws:(any Error).self) { try make(current,.display,forged) }
    let legacy = TableIntent(environment:.matrix,columnAlignments:[])
    let bytes = try JSONEncoder().encode(legacy)
    #expect(!String(decoding:bytes,as:UTF8.self).contains("displayProvenance"))
    #expect(try JSONDecoder().decode(TableIntent.self,from:bytes) == legacy)
}
