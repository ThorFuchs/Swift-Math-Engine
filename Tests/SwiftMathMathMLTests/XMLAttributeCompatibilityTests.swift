import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest

final class XMLAttributeCompatibilityTests: XCTestCase {
    func testAttributesAgreeWithIndependentXPathIncludingMissing() throws {
        let xml = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><mi mathvariant="normal" data-origin="alpha" scriptlevel="0">x</mi></math>"#
        let document = try XMLDocument(xmlString: xml)
        let element = try XCTUnwrap(try document.nodes(forXPath: "//*[local-name()='mi']").first as? XMLElement)
        for (name, expected) in [("mathvariant", "normal"), ("data-origin", "alpha"), ("scriptlevel", "0")] {
            let independent = try XCTUnwrap(try element.nodes(forXPath: "./@" + name).first?.stringValue)
            XCTAssertEqual(independent, expected)
            XCTAssertEqual(element.sm02Attribute(forName: name)?.stringValue, independent)
        }
        XCTAssertNil(try element.nodes(forXPath: "./@absent").first)
        XCTAssertNil(element.sm02Attribute(forName: "absent"))
    }
}
