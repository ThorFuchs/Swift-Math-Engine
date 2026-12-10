import SwiftMathModel
import SwiftMathFontData

/// Finite F0 geometry proof, NOT authentication that a document came from TeX.
/// Caller must first replay the exact public B request and compare the complete
/// document/producer, then verify current token, card and preparation identity.
/// No fonts, Apple handles, compiler or private prepared-metrics stand-in is used.
package enum KaTeXEmptyFractionValidation {
    package static let everydaySourceRevision = "W24.C.empty-fraction-everyday-validation.v1"

    /// Outside the finite semantic grammar returns false. An inconsistent actual
    /// result/profile/resource/metric contract throws. This never waives a bar
    /// required by positive-width content, including padded inner fractions.
    /// It does not authenticate source replay, the current card/token or owner.
    package static func permitsEverydaySource(_ result: LayoutResult, expectedResources: FontClosure) throws -> Bool {
        let request = result.request, list = result.displayList
        let document = request.notation, draft = document.draft
        guard request.profile == .rhoeTeXW24, list.profile == request.profile,
              list.producer == .layoutEngine(revision:KaTeXLayout.w24Revision),
              expectedResources.stage == .observed,
              request.resources == expectedResources, list.resources == expectedResources,
              document.schemaVersion == W24Contract.notationSchemaVersion,
              draft.atomContractRevision == FeatureContract.revision,
              draft.registry == (try W24Contract.sourceRegistry),
              draft.sources.primary.profile == W24Contract.sourceProfile,
              draft.producer == .compatibilityCompiler(revision:W24Contract.compilerProducer) else {
            throw ContractError.invalid("Everyday blank validation requires exact W24 profile/producer/source/resource identity")
        }
        guard case .katexCompatibility = expectedResources.resolution else {
            throw ContractError.invalid("Everyday blank validation requires actual compatibility resources")
        }
        guard request.nominalSize.value <= 4096, draft.nodes.count <= 16_384,
              list.budgets == document.budgets else {
            throw ContractError.limitExceeded("Everyday blank validation request budget")
        }
        var nodes: [NodeID: NotationNode] = [:]
        for node in draft.nodes {
            guard nodes.updateValue(node,forKey:node.id) == nil else {
                throw ContractError.invalid("Everyday blank validation duplicate notation node")
            }
        }
        guard Set(list.knownNodes) == Set(nodes.keys), list.knownNodes.count == nodes.count else {
            throw ContractError.invalid("Everyday blank validation lost original known nodes")
        }
        var proof = Proof(nodes:nodes,nominal:request.nominalSize.value,budgets:document.budgets)
        let initial = Style(level:draft.mode == .display ? 0:1,cramped:false)
        let box: Box
        do { box = try proof.buildFlat(draft.root,inherited:initial) }
        catch Outside.grammar { return false }
        guard proof.fractions > 0 else { return false }
        guard proof.visited.count == nodes.count, let rootStyle = proof.rootStyle else {
            throw ContractError.invalid("Everyday blank validation unreachable original node")
        }
        guard list.operations.isEmpty, box.primitives.isEmpty, box.ink == nil,
              list.metrics.inkBounds.origin.x.value == 0, list.metrics.inkBounds.origin.y.value == 0,
              list.metrics.inkBounds.width.value == 0, list.metrics.inkBounds.height.value == 0 else {
            throw ContractError.invalid("Everyday eligible blank has painted operations or nonzero ink")
        }
        let metrics = list.metrics
        let expectedAxis = request.nominalSize.value * 0.25 * rootStyle.multiplier
        guard metrics.advance.value == box.width,
              metrics.ascent.value == max(0,box.height), metrics.descent.value == max(0,box.depth),
              metrics.mathAxis.value == expectedAxis else {
            throw ContractError.invalid("Everyday blank actual logical metrics differ from finite compatibility proof")
        }
        return true
    }

    private enum Outside: Error { case grammar }

    private struct Proof {
        let nodes: [NodeID: NotationNode]
        let nominal: Double
        let budgets: EngineBudgets
        var fractions = 0
        var visited: Set<NodeID> = []
        var rootStyle: Style?

        private enum FlatStep {
            case enter(NodeID, Style, Int)
            case finish(NotationNode, Style, Int, Int)
        }

        /// Finite F0 equations/order in explicit frames. Result fragments
        /// contain only atomic fraction/group capsules (or no entries), so input
        /// nesting does not become recursive Box ownership on failure/destruction.
        mutating func buildFlat(_ root: NodeID, inherited: Style) throws -> Box {
            var pending: [FlatStep] = [.enter(root,inherited,1)]
            var values: [Box] = []
            while let step = pending.popLast() {
                switch step {
                case .enter(let id, let inherited, let depth):
                    guard depth <= min(128,budgets.depth), visited.count < min(16_384,budgets.nodes),
                          visited.insert(id).inserted, let node = nodes[id] else {
                        throw ContractError.invalid("F0 blank validation missing/reused/cyclic or over-budget node")
                    }
                    guard node.compatibilityFace == nil, node.coreText == nil, node.fontScope == nil,
                          node.atomClassOverride == nil, node.fontRecipe == nil, node.operatorIntent == nil,
                          node.delimiterIntent == nil, node.fenceIntent == nil, node.operatorNameAtom == nil,
                          node.glueIntent == nil, node.spaceIntent == nil, node.decorationIntent == nil,
                          node.generalizedFractionIntent == nil, node.rawDataAnnotation == nil else { throw Outside.grammar }
                    var style = node.mathStyle.map(Style.explicit) ?? inherited
                    if case .fraction(_,_,let forced,_) = node.kind {
                        if forced == .display { style = .explicit(.display) }
                        if forced == .text { style = .explicit(.text) }
                    }
                    if depth == 1 { rootStyle = style }
                    let first = values.count
                    switch node.kind {
                    case .row(let ids):
                        pending.append(.finish(node,style,first,ids.count))
                        for child in ids.reversed() { pending.append(.enter(child,style,depth+1)) }
                    case .group(let child):
                        pending.append(.finish(node,style,first,1))
                        pending.append(.enter(child,style,depth+1))
                    case .fraction(let numerator, let denominator, _, let bar):
                        guard bar else { throw Outside.grammar }
                        pending.append(.finish(node,style,first,2))
                        pending.append(.enter(denominator,style.denominator,depth+1))
                        pending.append(.enter(numerator,style.numerator,depth+1))
                    default: throw Outside.grammar
                    }
                case .finish(let node, let style, let first, let count):
                    guard first <= values.count, values.count-first == count else {
                        throw ContractError.invalid("Everyday blank validation result stack")
                    }
                    let children = (first..<values.count).map { values[$0] }
                    values.removeLast(count)
                    var box: Box
                    switch node.kind {
                    case .row:
                        let fragments = children.flatMap { $0.fragments ?? [$0] }
                        box = Box()
                        for child in fragments {
                            box.add(child,x:box.width,y:0); box.width += child.width
                        }
                        box.fragments = fragments
                    case .group:
                        box = children[0]; box.fragments = nil
                    case .fraction:
                        let n = children[0], d = children[1]
                        guard n.width == 0, d.width == 0 else { throw Outside.grammar }
                        let plan = try EmptyFractionGeometry.plan(numerator:n,denominator:d,style:style,
                            nominal:nominal,bar:true,node:node)
                        guard !plan.paintsRule else {
                            throw ContractError.invalid("F0 zero-width proof unexpectedly requires a bar")
                        }
                        fractions += 1
                        box = plan.box(numerator:n,denominator:d,node:node.id)
                    default: throw ContractError.invalid("Everyday blank validation reduction kind")
                    }
                    box.localStyle = style; values.append(box)
                }
            }
            guard values.count == 1 else { throw ContractError.invalid("Everyday blank validation root result") }
            return values.removeLast()
        }
    }
}
