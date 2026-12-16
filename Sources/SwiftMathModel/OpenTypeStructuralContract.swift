/// Explicit structural selection. No new source grammar, native capability or font fallback.
package enum OpenTypeStructuralContract {
    package static let accentScalars: Set<UInt32> = [0x0300,0x0301,0x0302,0x0303,0x0304,0x0306,0x0307,0x0308,0x030A,0x030C,0x20D7]
    package static let logicalScalars = OpenTypeEverydayContract.logicalScalars.union(accentScalars)
    package static let delimiterIDs = OpenTypeEverydayContract.delimiterIDs
}
