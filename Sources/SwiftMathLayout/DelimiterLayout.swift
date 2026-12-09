import SwiftMathModel
import SwiftMathFontData

extension Worker {
    private enum DelimiterFamily { case eventual, always, never }
    private func family(_ scalar: UInt32) -> DelimiterFamily {
        switch scalar {
        case 0x27e8, 0x27e9, 47, 92: .never
        case 40, 41, 91, 93, 123, 125, 0x2308...0x230b: .eventual
        default: .always
        }
    }

    func delimiter(_ node: NotationNode, style: Style, target: Double?) throws -> Box {
        var box = try delimiterGeometry(node,style:style,target:target)
        box.isClasslessMiddle = metrics.context.usesClasslessMiddlePolicy && node.delimiterIntent?.side == .middle
        return box
    }

    func featureDelimiter(_ node: NotationNode, definitionID: String, side: DelimiterSide, style: Style, target: Double) throws -> Box {
        try delimiterGeometry(node, style: style, target: target, suppliedIntent: .init(definitionID: definitionID, side: side, atomClass: .ordinary, size: .automatic(fence: node.id, participatesInSizing: true)))
    }

    private func delimiterGeometry(_ node: NotationNode, style: Style, target: Double?, suppliedIntent: DelimiterIntent? = nil) throws -> Box {
        guard let intent = suppliedIntent ?? node.delimiterIntent, let definition = intent.definition,
              metrics.operatorSelection?.delimiterIDs.contains(intent.definitionID) == true else {
            throw unsupported(node, "Unselected finite delimiter")
        }
        if definition.logicalText.isEmpty {
            var box = Box(); box.atom = intent.atomClass
            box.width = intent.nullPolicy == .texNullSpace ? 0.12 * nominal : 0
            return box
        }
        guard let scalar = definition.logicalText.unicodeScalars.first?.value,
              definition.logicalText.unicodeScalars.count == 1 else { throw unsupported(node, "Non-scalar delimiter") }
        let fixedSize: Int?
        switch intent.size {
        case .fixed(let command, let size):
            guard metrics.operatorSelection?.fixedCommands.contains(command) == true else { throw unsupported(node, "Unselected fixed delimiter command") }
            fixedSize = size
        case .automatic(_, let participates):
            // Hidden grouped middles retain the pin's initial size1; participating
            // markers have zero measurement until their owning fence is sized.
            if intent.side == .middle && target == nil {
                if participates { var box = Box(); box.atom = intent.atomClass; return box }
                fixedSize = 1
            } else if target == nil {
                var box = Box(); box.atom = intent.atomClass; return box
            } else { fixedSize = nil }
        }
        let kind = family(scalar)
        if let size = fixedSize {
            guard (1...4).contains(size) else { throw unsupported(node, "Unbounded fixed delimiter size") }
            if kind == .always {
                return try stackedDelimiter(scalar, target: [0,1.2,1.8,2.4,3.0][size] * nominal,
                    axis: 0.25 * nominal, node: node, atom: intent.atomClass)
            }
            return try operatorGlyph(scalar, face: [.size1,.size2,.size3,.size4][size-1],
                em: nominal, atom: intent.atomClass, node: node)
        }
        guard let target, target.isFinite, target >= 0 else { throw unsupported(node, "Invalid automatic delimiter target") }
        let start = min(2, 3-style.level)
        for i in start..<3 {
            let scale = [0.5,0.7,1.0][i]
            guard let metric = KaTeXMetrics.character(scalar, face: .main) else { continue }
            if (metric.height + metric.depth) * nominal * scale > target {
                let glyph = try operatorGlyph(scalar, face: .mainRegular, em: nominal * scale, atom: intent.atomClass, node: node)
                return centeredDelimiter(glyph, fromAxis: 0.25 * nominal * scale, toAxis: 0.25 * nominal * style.multiplier)
            }
        }
        if kind != .always {
            for (face, shared) in [(KaTeXFace.size1,KaTeXFontFace.size1),(.size2,.size2),(.size3,.size3),(.size4,.size4)] {
                guard let metric = KaTeXMetrics.character(scalar, face: face) else { continue }
                if (metric.height + metric.depth) * nominal > target || (kind == .never && face == .size4) {
                    let glyph = try operatorGlyph(scalar, face: shared, em: nominal, atom: intent.atomClass, node: node)
                    return centeredDelimiter(glyph, fromAxis: 0.25 * nominal, toAxis: 0.25 * nominal * style.multiplier)
                }
            }
        }
        return try stackedDelimiter(scalar, target: target, axis: 0.25 * nominal * style.multiplier, node: node, atom: intent.atomClass)
    }

    private func centeredDelimiter(_ value: Box, fromAxis: Double, toAxis: Double) -> Box {
        let y = toAxis-fromAxis
        var result = Box(); result.width = value.width; result.atom = value.atom
        result.add(value, x: 0, y: y)
        result.height = value.height+y; result.depth = value.depth-y
        return result
    }

    func fence(_ node: NotationNode, nodes: [NodeID: NotationNode], styles: [NodeID: Style], boxes: [NodeID: Box]) throws -> Box {
        guard let intent = node.fenceIntent, let body = boxes[intent.body],
              let style = styles[node.id], let left = nodes[intent.left], let right = nodes[intent.right] else {
            throw ContractError.invalid("Missing validated fence state")
        }
        if let actual = nodes[intent.body] { try requireNonnegativeIntrinsic(body, node: actual) }
        func target(_ local: Style) -> Double {
            let axis = 0.25 * nominal * local.multiplier
            let distance = max(body.height-axis, body.depth+axis)
            return max(distance / 500 * 901, 2 * distance - 0.5 * nominal)
        }
        var replacements: [NodeID: Box] = [:]
        var todo = [intent.body]
        while let id = todo.popLast(), let current = nodes[id] {
            // A cell is an independent math list; an outer fence cannot capture
            // or resize a marker across the table containment boundary.
            if case .table = current.kind { continue }
            if let delimiter = current.delimiterIntent,
               case .automatic(let owner, let participates) = delimiter.size, owner == node.id && participates {
                guard let local = styles[id] else { throw ContractError.invalid("Missing local middle style") }
                replacements[id] = try self.delimiter(current, style: local, target: max(0,target(local)))
            }
            if current.fenceIntent == nil { todo.append(contentsOf: current.kind.children) }
        }
        let content = try rebuildFenceBody(intent.body, replacements: replacements,
            nodes: nodes, styles: styles, boxes: boxes).box
        if let actual = nodes[intent.body] { try requireNonnegativeIntrinsic(content, node: actual) }
        let leftBox = try delimiter(left, style: styles[left.id] ?? style, target: max(0,target(styles[left.id] ?? style)))
        let rightBox = try delimiter(right, style: styles[right.id] ?? style, target: max(0,target(styles[right.id] ?? style)))
        try preflightCombination([leftBox, content, rightBox])
        var result = Box(); result.atom = .inner
        result.add(leftBox, x: 0, y: 0)
        result.add(content, x: leftBox.width, y: 0)
        result.add(rightBox, x: leftBox.width+content.width, y: 0)
        result.width = leftBox.width+content.width+rightBox.width
        return result
    }

    // Preserve the original left-to-right postorder, including unchanged paths
    // and their depth/state errors. Heap work/value stacks replace native
    // recursive frames; only changed transparent paths recompute geometry.
    func rebuildFenceBody(_ root: NodeID, replacements: [NodeID: Box],
                          nodes: [NodeID: NotationNode], styles: [NodeID: Style],
                          boxes: [NodeID: Box]) throws -> (box: Box, changed: Bool) {
        var pending: [(id: NodeID, depth: Int, finishing: Bool)] = [(root, 1, false)]
        var values: [(box: Box, changed: Bool)] = []
        while let visit = pending.popLast() {
            guard visit.depth <= 128, let current = nodes[visit.id],
                  let original = boxes[visit.id], let local = styles[visit.id] else {
                throw ContractError.invalid("Missing bounded fence body state")
            }
            if !visit.finishing {
                if let replacement = replacements[visit.id] { values.append((replacement, true)); continue }
                if current.fenceIntent != nil { values.append((original, false)); continue }
                if case .table = current.kind { values.append((original, false)); continue }
                pending.append((visit.id, visit.depth, true))
                for child in current.kind.children.reversed() {
                    pending.append((child, visit.depth + 1, false))
                }
                continue
            }
            let count = current.kind.children.count
            guard values.count >= count else { throw ContractError.invalid("Missing bounded fence body state") }
            let childRange = (values.count - count)..<values.count
            let changed = childRange.contains { values[$0].changed }
            // Do not retain an ArraySlice across removeLast: that would force
            // a copy of the unrelated value-stack prefix on every reduction.
            let childBoxes = changed ? childRange.map { values[$0].box } : []
            // Avoid invoking the generic bulk-removal path for leaves. The
            // value stack is already unchanged when there are no children.
            if count != 0 { values.removeLast(count) }
            guard changed else { values.append((original, false)); continue }
            var result: Box
            switch current.kind {
            case .row:
                try preflightCombination(childBoxes)
                result = try fontStyleRow(childBoxes, fallback: local)
            case .group:
                guard current.decorationIntent == nil else { throw unsupported(current, "Participating middle crosses a decoration sizing boundary") }
                guard let child = childBoxes.first else { throw ContractError.invalid("Missing group child") }
                result = child; result.atom = .ordinary; result.fragments = nil; result.italic = 0; result.isSymbol = false
                result.isClasslessMiddle = false
            default: throw unsupported(current, "Participating middle crosses a nontransparent sizing boundary")
            }
            if let op = current.operatorIntent { result = try sealOperator(result, intent: op, style: local, node: current) }
            if let atom = current.atomClassOverride { result.atom = atom; result.fragments = nil; result.isClasslessMiddle = false }
            result.localStyle = local
            values.append((result, true))
        }
        guard values.count == 1, let result = values.first else {
            throw ContractError.invalid("Missing bounded fence body state")
        }
        return result
    }

    private func stackedDelimiter(_ scalar: UInt32, target: Double, axis: Double, node: NotationNode, atom: AtomClass) throws -> Box {
        // Each entry is [top, repeat, bottom, optional middle], in logical
        // physical-piece space. The source delimiter remains the operation owner.
        let tuple: (KaTeXFontFace,UInt32,UInt32,UInt32,UInt32?,OperatorPathShape?,Double?)
        switch scalar {
        case 0x2191: tuple = (.size1,0x2191,0x23d0,0x23d0,nil,nil,nil)
        case 0x2193: tuple = (.size1,0x23d0,0x23d0,0x2193,nil,nil,nil)
        case 0x2195: tuple = (.size1,0x2191,0x23d0,0x2193,nil,nil,nil)
        case 0x21d1: tuple = (.size1,0x21d1,0x2016,0x2016,nil,nil,nil)
        case 0x21d3: tuple = (.size1,0x2016,0x2016,0x21d3,nil,nil,nil)
        case 0x21d5: tuple = (.size1,0x21d1,0x2016,0x21d3,nil,nil,nil)
        case 0x2223: tuple = (.size1,scalar,scalar,scalar,nil,.vert,0.333)
        case 0x2225: tuple = (.size1,scalar,scalar,scalar,nil,.doublevert,0.556)
        case 91: tuple = (.size4,0x23a1,0x23a2,0x23a3,nil,.lbrack,0.667)
        case 93: tuple = (.size4,0x23a4,0x23a5,0x23a6,nil,.rbrack,0.667)
        case 0x230a: tuple = (.size4,0x23a2,0x23a2,0x23a3,nil,.lfloor,0.667)
        case 0x230b: tuple = (.size4,0x23a5,0x23a5,0x23a6,nil,.rfloor,0.667)
        case 0x2308: tuple = (.size4,0x23a1,0x23a2,0x23a2,nil,.lceil,0.667)
        case 0x2309: tuple = (.size4,0x23a4,0x23a5,0x23a5,nil,.rceil,0.667)
        case 40: tuple = (.size4,0x239b,0x239c,0x239d,nil,.lparen,0.875)
        case 41: tuple = (.size4,0x239e,0x239f,0x23a0,nil,.rparen,0.875)
        case 123: tuple = (.size4,0x23a7,0x23aa,0x23a9,0x23a8,nil,nil)
        case 125: tuple = (.size4,0x23ab,0x23aa,0x23ad,0x23ac,nil,nil)
        case 0x27ee: tuple = (.size4,0x23a7,0x23aa,0x23a9,nil,nil,nil)
        case 0x27ef: tuple = (.size4,0x23ab,0x23aa,0x23ad,nil,nil,nil)
        case 0x23b0: tuple = (.size4,0x23a7,0x23aa,0x23ad,nil,nil,nil)
        case 0x23b1: tuple = (.size4,0x23ab,0x23aa,0x23a9,nil,nil,nil)
        default: throw unsupported(node, "No finite stack recipe for delimiter")
        }
        let (face,top,repeatScalar,bottom,middle,path,width) = tuple
        // Authenticate even the pieces represented by a finite continuous path.
        let topBox = try operatorGlyph(top, face: face, em: nominal, atom: atom, node: node)
        let bottomBox = try operatorGlyph(bottom, face: face, em: nominal, atom: atom, node: node)
        let repeatBox = try operatorGlyph(repeatScalar, face: face, em: nominal, atom: atom, node: node)
        let middleBox = try middle.map { try operatorGlyph($0, face: face, em: nominal, atom: atom, node: node) }
        let topHeight = topBox.height+topBox.depth, bottomHeight = bottomBox.height+bottomBox.depth
        let middleHeight = (middleBox?.height ?? 0)+(middleBox?.depth ?? 0)
        let factor = middle == nil ? 1.0 : 2.0
        let repeatHeight = repeatBox.height+repeatBox.depth
        guard repeatHeight > 0, target.isFinite, target/nominal <= 4096 else { throw ContractError.limitExceeded("Delimiter target budget") }
        let count = max(0, ((target-topHeight-bottomHeight-middleHeight)/(factor*repeatHeight)).rounded(.up))
        guard count <= 4096 else { throw ContractError.limitExceeded("Delimiter repeat budget") }
        let height = topHeight+bottomHeight+middleHeight+count*factor*repeatHeight
        let depth = height/2-axis
        var result = Box(); result.atom = atom; result.width = width.map { $0*nominal } ?? max(topBox.width,bottomBox.width,repeatBox.width,middleBox?.width ?? 0)
        if let path {
            let middleUnits = ((height-topHeight-bottomHeight)/nominal*1000).rounded()
            let drawnHeight = (height/nominal*1000).rounded()/1000*nominal
            let top = drawnHeight-depth
            result.primitives = [.operatorPath(path,middleUnits,nominal,0,top,node.id)]
            result.ink = OperatorGeometry.ink(shape:path,middle:middleUnits,em:nominal,x:0,top:top)
            result.height = top; result.depth = depth
            return result
        }
        let overlap = 0.008*nominal
        var cursor = -depth
        result.add(bottomBox, x: 0, y: cursor+bottomBox.depth)
        cursor += bottomHeight-overlap
        let innerHeight = (height-topHeight-bottomHeight-middleHeight)/factor+2*overlap
        func addInner(to box: inout Box, bottom: Double) throws {
            let drawn = (innerHeight/nominal*1000).rounded()/1000*nominal
            let ranges: [(Double,Double)]
            switch repeatScalar {
            case 0x23d0: ranges = [(0.312,0.355)]
            case 0x2016: ranges = [(0.257,0.300),(0.478,0.521)]
            case 0x23aa: ranges = [(0.384,0.504)]
            default: throw unsupported(node, "Unknown finite inner-piece contour")
            }
            for (left,right) in ranges { box.addRule(x:left*nominal,y:bottom,width:(right-left)*nominal,height:drawn,node:node.id) }
        }
        try addInner(to:&result,bottom:cursor); cursor += innerHeight-overlap
        if let middleBox {
            result.add(middleBox,x:0,y:cursor+middleBox.depth); cursor += middleHeight-overlap
            try addInner(to:&result,bottom:cursor); cursor += innerHeight-overlap
        }
        result.add(topBox,x:0,y:cursor+topBox.depth)
        result.height = height-depth; result.depth = depth
        return result
    }
}
