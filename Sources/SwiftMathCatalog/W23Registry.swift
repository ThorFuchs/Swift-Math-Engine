import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {


    package var isW23CommonSource: Bool {
        manifest.schemaVersion == W23Contract.schemaVersion
            && manifest.sourceProfile == W23Contract.sourceProfile
            && manifest.upstreamCommit == W23Contract.katexCommit
            && identity.revision == W23Contract.registryRevision
            && identity.digest.hex == W23Contract.registryDigest
    }

    package var isW23SourceSelection: Bool { isW23CommonSource }
}
