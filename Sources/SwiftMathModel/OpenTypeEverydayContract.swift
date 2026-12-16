/// Exact new source/resource selection; no native capability or glyph fallback is implied.
package enum OpenTypeEverydayContract {
    package static let metricsRevision = "W24.C.opentype-metrics.everyday.v1"
    package static let layoutPolicy = "W24.C.opentype-everyday.v1"
    package static let logicalScalars:Set<UInt32> = OpenTypeCoreContract.logicalScalars.union([0x2A,0x2D,0x2209,0x2260]).union(SymbolAtomContract.katexExtensionScalars)
    package static let delimiterIDs = OpenTypeCoreContract.delimiterIDs
}
