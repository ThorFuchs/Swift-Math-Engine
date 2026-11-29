import RhoeMathFixtureKit
import RhoeMathLayout

let library = try FixtureLibrary.loadE21FractionProfiles()
precondition(library.admission.catalogSHA256 == "e4a744a6fea72cb306cc5d2db59949ad1cb45e634b7ead6206b9904db8e1301c")
precondition(library.admission.projectionSHA256 == "99737a6a6bc48db10013b30c84eb075bf5c1394a6c09717947129e94151417c4")
precondition(KaTeXLayout.revision == "W01.C.katex-layout.v2")
precondition(OpenTypeLayout.revision == "W17.C.opentype-layout.v1")
print("fixture-catalog=verified fixture-projection=verified katex-revision=verified opentype-revision=verified")
