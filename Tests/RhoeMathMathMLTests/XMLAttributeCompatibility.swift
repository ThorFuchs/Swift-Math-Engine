import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

extension XMLElement {
    // Linux FoundationXML's named lookup does not return unqualified attributes
    // on namespaced MathML elements. Attribute enumeration preserves the same
    // names and values; the XPath control qualifies this test-only adaptation.
    func sm02Attribute(forName name: String) -> XMLNode? {
        #if os(Linux)
        return attributes?.first { $0.name == name }
        #else
        return attribute(forName: name)
        #endif
    }
}
