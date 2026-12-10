import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static var fontsF1Identity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f1.v3", digest: SHA256Digest("254fe72674f7008c06ac8e84a9b7c31f0824c97a7eb0a151552d5f15c90e35f7")) }
    }
    package static var fontsF2Identity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f2.v3", digest: SHA256Digest("0af3cf8e10945f56fa296352d14403987b0cd5ad2833e653f74738f10ccb6c6a")) }
    }
}
