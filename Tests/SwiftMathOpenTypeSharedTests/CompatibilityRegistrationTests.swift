import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData

@Test func w18RegisteredDelimiterSelectionsAppendOnlyAuthoritativeThirtyFour() throws {
    for (old,new) in [(try RegistrySnapshot.featuresStretchDotless(),try RegistrySnapshot.featuresStretchDotlessV2()),
                      (try RegistrySnapshot.featuresDisplayDotless(),try RegistrySnapshot.featuresDisplayDotlessV2())] {
        #expect(new.manifest.symbols.count == old.manifest.symbols.count + 34)
        #expect(Array(new.manifest.symbols.prefix(old.manifest.symbols.count)) == old.manifest.symbols)
        #expect(new.manifest.commands == old.manifest.commands)
        #expect(new.manifest.table == old.manifest.table)
        #expect(new.symbol(for:"[")?.atomClass == .open)
        #expect(new.symbol(for:"]")?.atomClass == .close)
        #expect(new.symbol(for:"\\lparen")?.text == "(")
        #expect(new.symbol(for:"\\rparen")?.text == ")")
        #expect(old.symbol(for:"[") == nil)
        for symbol in new.manifest.symbols.suffix(34) {
            #expect(symbol.compatibilityFace == nil && symbol.fontRecipeID == nil && symbol.builtinAlias == nil)
        }
    }
    #expect(try RegistrySnapshot.featuresStretchDotlessV2Identity == FeatureContract.stretchDotlessSourceRegistryV2)
    #expect(try RegistrySnapshot.featuresDisplayDotlessV2Identity == TableContract.displaySourceRegistryV2)
    #expect(KaTeXPreparationContext.featuresStretchDotlessV2.layoutProfile == .rhoeTeXFeaturesV4)
    #expect(KaTeXPreparationContext.featuresDisplayDotlessV2.layoutProfile == .rhoeTeXFeaturesV5)
    #expect(KaTeXPreparationContext.featuresStretchDotless.layoutProfile == .rhoeTeXFeaturesV2)
}
