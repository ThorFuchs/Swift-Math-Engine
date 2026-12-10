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

    package var isW23RawDataLiteral: Bool {
        manifest.schemaVersion == RawDataContract.registrySchemaVersion
            && manifest.sourceProfile == RawDataContract.sourceProfile
            && manifest.upstreamCommit == W23Contract.katexCommit
            && identity.revision == RawDataContract.registryRevision
            && identity.digest.hex == RawDataContract.registrySHA256
    }
    package var isW23SourceSelection: Bool { isW23CommonSource || isW23RawDataLiteral }
}
