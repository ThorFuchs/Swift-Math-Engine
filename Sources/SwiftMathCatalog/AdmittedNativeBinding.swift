import Foundation
import SwiftMathDigest
import SwiftMathModel

extension AdmittedNativeBinding {
    /// Loads the exact admitted source lane, independently of native success.
    package func registrySnapshot() throws -> RegistrySnapshot {
        let result: RegistrySnapshot
        switch selection {
        case .e24CompatibilityEveryday, .e24OpenTypeEveryday, .rc1OpenTypeStructural, .rc1OpenTypeBraceLabels: result = try .w24EverydaySource()
        }
        guard result.identity == registry else { throw ContractError.invalid("Native binding registry mismatch") }
        return result
    }

    /// Historical card bytes are embedded unchanged and remain inspectable.
    package func admissionCardData() throws -> Data {
        let name: String
        switch selection {
        case .e24CompatibilityEveryday: name = "E25_W24_COMPATIBILITY_CARD"
        case .e24OpenTypeEveryday: name = "E25_W24_OPENTYPE_CARD"
        case .rc1OpenTypeStructural: name = "RC1_OPENTYPE_STRUCTURAL_CARD"
        case .rc1OpenTypeBraceLabels: name = "RC1_OPENTYPE_BRACE_LABEL_CARD"
        }
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw ContractError.invalid("Admitted native card resource missing")
        }
        let data = try Data(contentsOf: url)
        _ = try validateAdmissionCard(data)
        return data
    }

    /// Exact-byte identity plus the shared resource decoder; a foreign card
    /// cannot be reused with another source lane or relabelled as O3.
    package func validateAdmissionCard(_ data: Data) throws -> FontClosure {
        guard data.count <= 131_072,
              Digest.hex(Digest.sha256(data)) == cardSHA256.hex else {
            throw ContractError.invalid("Native binding admission card bytes mismatch")
        }
        struct Card: Decodable { let resources: FontClosure }
        return try JSONDecoder().decode(Card.self, from: data).resources
    }
}
