import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Real font preparation and public layout, manual shared DTO input only.
/// B source/Core and D drawing are explicitly outside these controls.
final class FeatureTypedLayoutTests: XCTestCase {
    private func document(_ kind: DecorationKind, count: Int? = nil, label: Bool = false,
                          opposite: Bool = false, accentScript: Bool = false, labelCount: Int = 1, style: MathStyle = .text,
                          emptyBody: Bool = false, mode: MathMode = .inline,
                          budget: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key:.init(documentID:"C15.typed."+kind.rawValue,revision:1),
            text:"C15 manual typed contract input; not parsed TeX",profile:.katex019)
        let origin = NotationOrigin(spans:[try source.span(0..<source.text.utf8.count)])
        let body = NotationNode(id:.init(rawValue:109),kind:emptyBody ? .row([]) : .atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let decor = NotationNode(id:.init(rawValue:47),kind:.group(body.id),
            origin:.init(spans:origin.spans,recipeID:FeatureContract.decorationRecipeID(kind)),
            decorationIntent:.init(kind:kind,nucleus:emptyBody ? .composite : .character,wideSourceItems:count))
        var nodes = [body,decor], root = decor.id
        if accentScript {
            let script = NotationNode(id:.init(rawValue:223),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
            let wrapper = NotationNode(id:.init(rawValue:89),kind:.scripts(base:decor.id,lower:nil,upper:script.id,placement:.side),origin:origin)
            nodes += [script,wrapper]; root = wrapper.id
        }
        if label {
            let text: NotationNode
            if labelCount == 1 {
                text = .init(id:.init(rawValue:211),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
            } else {
                let letters = (0..<labelCount).map { i in
                    NotationNode(id:.init(rawValue:UInt32(700+i)),kind:.atom(text:"A",role:.identifier,atomClass:.ordinary,variant:.normal),origin:origin)
                }
                nodes += letters
                text = .init(id:.init(rawValue:211),kind:.row(letters.map(\.id)),origin:origin)
            }
            let wrapper = NotationNode(id:.init(rawValue:83),kind:.scripts(base:decor.id,
                lower:kind == .underbrace ? text.id : nil,upper:kind == .overbrace ? text.id : nil,placement:.limits),origin:origin)
            nodes += [text,wrapper]; root = wrapper.id
            if opposite {
                let side = NotationNode(id:.init(rawValue:303),kind:.atom(text:"b",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
                let outer = NotationNode(id:.init(rawValue:17),kind:.scripts(base:wrapper.id,
                    lower:kind == .overbrace ? side.id : nil,upper:kind == .underbrace ? side.id : nil,placement:.side),origin:origin)
                nodes += [side,outer]; root = outer.id
            }
        }
        let styled = NotationNode(id:.init(rawValue:521),kind:.row([root]),origin:origin,mathStyle:style)
        nodes.append(styled)
        return try .init(.init(sources:.init(primary:source),registry:RegistrySnapshot.featuresPrimaryIdentity,
            mode:mode,producer:.manualContractFixture(id:"C15.feature-typed-not-B"),root:styled.id,nodes:nodes,
            atomContractRevision:FeatureContract.revision),budgets:budget)
    }
    private func laid(_ doc: ValidatedNotationDocument, owner: KaTeXFontProvider) throws -> LayoutResult {
        let request = try LayoutRequest(notation:doc,profile:.rhoeTeXFeaturesV1,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Typed primary layout unavailable")
        }
        return result
    }
    private func fractionDocument(_ command: FeatureFractionCommand, outer: MathStyle) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key:.init(documentID:"C15.typed-fraction."+command.rawValue,revision:1),text:"manual shared fraction DTO; not TeX",profile:.katex019)
        let origin = NotationOrigin(spans:[try source.span(0..<source.text.utf8.count)])
        let n = NotationNode(id:.init(rawValue:19),kind:.atom(text:"x",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let d = NotationNode(id:.init(rawValue:73),kind:.atom(text:"y",role:.identifier,atomClass:.ordinary,variant:.italic),origin:origin)
        let binomial = [.binom,.dbinom,.tbinom].contains(command)
        let forced: FeatureFractionStyle = [.dfrac,.dbinom].contains(command) ? .display : [.tfrac,.tbinom].contains(command) ? .text : .inherited
        let intent = GeneralizedFractionIntent(command:command,style:forced,thickness:binomial ? .none : .defaultRule,
                                               leftDelimiterID:binomial ? "(" : nil,rightDelimiterID:binomial ? ")" : nil)
        let fraction = NotationNode(id:.init(rawValue:31),kind:.fraction(numerator:n.id,denominator:d.id,style:forced.legacyStyle,bar:!binomial),
            origin:.init(spans:origin.spans,recipeID:FeatureContract.fractionRecipeID(command)),generalizedFractionIntent:intent)
        let root = NotationNode(id:.init(rawValue:401),kind:.row([fraction.id]),origin:origin,mathStyle:outer)
        return try .init(.init(sources:.init(primary:source),registry:RegistrySnapshot.featuresPrimaryIdentity,mode:.inline,
            producer:.manualContractFixture(id:"C15.feature-typed-not-B"),root:root.id,nodes:[d,root,n,fraction],atomContractRevision:FeatureContract.revision))
    }
}
