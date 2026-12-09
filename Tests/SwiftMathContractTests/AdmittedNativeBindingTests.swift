import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func admittedNativeBindingRejectsForeignTuples() throws {
    for selection in AdmittedNativeSelection.allCases {
        let binding = try AdmittedNativeBinding(selection)
        let data = try JSONEncoder().encode(binding)
        #expect(try JSONDecoder().decode(AdmittedNativeBinding.self, from: data) == binding)
        #expect(try binding.registrySnapshot().identity == binding.registry)
        let resources = try binding.validateAdmissionCard(binding.admissionCardData())
        #expect(!resources.fonts.isEmpty)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["revision", "compilerProducer", "preparationContext", "providerProducer", "metricsProducer", "layoutProducer", "admissionSHA", "operationSHA", "rendererProducer"] {
            var bad = object; bad[key] = "foreign"
            let bytes = try JSONSerialization.data(withJSONObject: bad)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(AdmittedNativeBinding.self, from: bytes) }
        }
        for other in AdmittedNativeSelection.allCases where other != selection {
            let foreign = try AdmittedNativeBinding(other)
            var bad = object; bad["profile"] = foreign.profile.rawValue
            #expect(throws: (any Error).self) { try JSONDecoder().decode(AdmittedNativeBinding.self, from: JSONSerialization.data(withJSONObject: bad)) }
            if foreign.cardSHA256 != binding.cardSHA256 {
                #expect(throws: (any Error).self) { try binding.validateAdmissionCard(foreign.admissionCardData()) }
            }
        }
        var corrupt = try binding.admissionCardData(); corrupt.append(10)
        #expect(throws: (any Error).self) { try binding.validateAdmissionCard(corrupt) }
    }
    #expect(try AdmittedNativeBinding(.e18Compatibility).profile == .rhoeTeXFeaturesV5)
    #expect(try AdmittedNativeBinding(.e18OpenTypeScripts).profile == .openTypeO1V2)
    #expect(try AdmittedNativeBinding(.e18OpenTypeFractions).profile == .openTypeO2)
    #expect(AdmittedNativeSelection(rawValue: "opentype-o3") == nil)
}
