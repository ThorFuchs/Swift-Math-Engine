import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

let xml = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><mi mathvariant="normal" data-origin="alpha">x</mi></math>"#
let document = try XMLDocument(xmlString: xml)
guard let owner = try document.nodes(forXPath: "//*[local-name()='mi']").first as? XMLElement else { fatalError("missing element") }
for name in ["mathvariant", "data-origin", "absent"] {
    let byName = owner.attribute(forName: name)?.stringValue ?? "<nil>"
    let byList = owner.attributes?.first(where: { $0.name == name })?.stringValue ?? "<nil>"
    let byXPath = try owner.nodes(forXPath: "./@" + name).first?.stringValue ?? "<nil>"
    print("SM02_XML name=\(name) attribute=\(byName) list=\(byList) xpath=\(byXPath)")
}
