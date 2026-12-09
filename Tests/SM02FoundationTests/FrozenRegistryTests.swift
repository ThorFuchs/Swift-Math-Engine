import Foundation
import Testing
import SwiftMathDigest
import SwiftMathCatalog

// Frozen from the sealed donor's registry identities, independent of the adapter.
@Test func frozenRegistriesPreserveBytesAndIdentity() throws {
    let cases: [(String, String, () throws -> Data, () throws -> RegistrySnapshot)] = [
        ("authoringPrimary", "4d2fc525df96125b79a0e26985c965deeea4cb79dee7aefa17e2137551eb7fcb", RegistrySnapshot.authoringPrimaryManifestData, RegistrySnapshot.authoringPrimary),
        ("authoringStretch", "327393461765387aba5b49499b5b38b8c6a6a3caf91cf2cf4a1953bbd2e39231", RegistrySnapshot.authoringStretchManifestData, RegistrySnapshot.authoringStretch),
        ("featuresPrimaryDotless", "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2", RegistrySnapshot.featuresPrimaryDotlessManifestData, RegistrySnapshot.featuresPrimaryDotless),
        ("featuresStretchDotless", "913ddb25ef9441ee2ff35d200cc9e38e186009f4b8a14ea81664d0c8da7d41cc", RegistrySnapshot.featuresStretchDotlessManifestData, RegistrySnapshot.featuresStretchDotless),
        ("featuresStretchDotlessV2", "8db1330b7a9ac43646ee44815e1ea59df0a90c2fe65d3630ed01de55156e40cb", RegistrySnapshot.featuresStretchDotlessV2ManifestData, RegistrySnapshot.featuresStretchDotlessV2),
        ("featuresDisplayDotless", "f838c82d6e7e2e924f7c2999842649f0ff8e080ac16fc8cbcabcfc18e9a511b6", RegistrySnapshot.featuresDisplayDotlessManifestData, RegistrySnapshot.featuresDisplayDotless),
        ("featuresDisplayDotlessV2", "e727e3e79122373e1daedef5bb9d2d692b6dd5b096d7de9a1a1d602d51ee064a", RegistrySnapshot.featuresDisplayDotlessV2ManifestData, RegistrySnapshot.featuresDisplayDotlessV2),
        ("fontsF1Dotless", "56e04a7c7540c7b8bd12a6f7560c1eb4ee0abe28a0f8e36ccd667c3a97d804d1", RegistrySnapshot.fontsF1DotlessManifestData, RegistrySnapshot.fontsF1Dotless),
        ("fontsF2Dotless", "5057d7da1e06523d6e88060c05a14efa2f68fecfa319e20c1af8de12d5dfcb6f", RegistrySnapshot.fontsF2DotlessManifestData, RegistrySnapshot.fontsF2Dotless),
        ("fontsF1", "254fe72674f7008c06ac8e84a9b7c31f0824c97a7eb0a151552d5f15c90e35f7", RegistrySnapshot.fontsF1ManifestData, RegistrySnapshot.fontsF1),
        ("fontsF2", "0af3cf8e10945f56fa296352d14403987b0cd5ad2833e653f74738f10ccb6c6a", RegistrySnapshot.fontsF2ManifestData, RegistrySnapshot.fontsF2),
        ("operatorsAndFunctions", "8c655283b67e9f8e1e52e939b0815f22e23cf5a6f8ac6cdc2ce098db6598fd59", RegistrySnapshot.operatorsAndFunctionsManifestData, RegistrySnapshot.operatorsAndFunctions),
        ("operatorsAndDelimiters", "53d37d78be3be138bc3710e928828a7fb3be89a3e6ccb6a270ecf73d8d194e2f", RegistrySnapshot.operatorsAndDelimitersManifestData, RegistrySnapshot.operatorsAndDelimiters),
        ("symbolsMain", "851f03ad0fcf499c4bac4c1fb9ff405cbb027d5b3f46c9185829a0c06792db7f", RegistrySnapshot.symbolsMainManifestData, RegistrySnapshot.symbolsMain),
        ("symbolsAMS", "ed98add1962633b690dbf040121b38bc7f46fe5014dfbd7288767f5913a0b83e", RegistrySnapshot.symbolsAMSManifestData, RegistrySnapshot.symbolsAMS),
        ("symbolsAll", "0d45a89201300f34fa38e6926c70ec55d0db9d128940908fcdefcc6f942c03a7", RegistrySnapshot.symbolsAllManifestData, RegistrySnapshot.symbolsAll),
        ("greek95", "e1461b8aa91f2803585643fa53acd20aec2a291796efe7975409b18b89e37808", RegistrySnapshot.greek95ManifestData, RegistrySnapshot.greek95),
        ("greek98", "5d6992e6a890a88910c15d6bac49d88d210cfc6c2b0c1ac024ab22b8e9749580", RegistrySnapshot.greek98ManifestData, RegistrySnapshot.greek98),
        ("greek123", "090903e77fa50344565d84debc1a91ac0b2b0614b7ae9fd6f32ac668048926a3", RegistrySnapshot.greek123ManifestData, RegistrySnapshot.greek123),
        ("ordinaryASCII", "153637c3d02575521cf851fdb55ae62f48bca8975f825cc0908dbb52d26de0a3", RegistrySnapshot.ordinaryASCIIManifestData, RegistrySnapshot.ordinaryASCII),
        ("selected", "b08902320b93f1f4376ba7c0406fcb785e3aad116bef8a586e45ca796122c298", RegistrySnapshot.selectedManifestData, RegistrySnapshot.selected),
        ("firstSlice", "d65991d76f168c313a670f2437641e6a92e28249006a0ac6ee8b0377f9bbb4f7", RegistrySnapshot.firstSliceManifestData, RegistrySnapshot.firstSlice),
        ("tablesPrimary", "ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095", RegistrySnapshot.tablesPrimaryManifestData, RegistrySnapshot.tablesPrimary),
        ("tablesStretch", "76e19710ba23b5d9679bc77415f4763b2cd603e1b2815376a5a58fd72ea2dbb4", RegistrySnapshot.tablesStretchManifestData, RegistrySnapshot.tablesStretch),
    ]
    for (name, expected, read, select) in cases {
        let data = try read()
        let actual = Digest.hex(Digest.sha256(data))
        print("SM02_REGISTRY id=\(name) bytes=\(data.count) sha256=\(actual)")
        #expect(actual == expected, "\(name) bytes")
        #expect(try select().identity.digest.hex == expected, "\(name) identity")
    }
}
