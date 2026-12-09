import Foundation
import CoreText
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts

/// A new combined resource owner around the unchanged W24 math request gate.
/// The initial physical selection is one same-style text-only source run.
package final class OpenTypeMathTextOwner: NativeFontAccess {
    package let math: OpenTypeFontProvider
    package let closure: FontClosure
    private let thread: pthread_t
    private let shapers: [OpenTypeTextFace: OpenTypeStyledTextShaper]
    private let size: DrawingPoints
    private var active: LayoutRequest?
    private var activeMath: LayoutRequest?
    private var activeToken: RequestToken?
    private var expandedFonts = false
    private var closed = false

    package convenience init(mathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints) throws {
        try self.init(mathData: mathData, textData: textData, nominalSize: nominalSize,
                      profile: .openTypeW24, physicalRoleData: nil, decorationRoleData: nil)
    }

    /// Explicit combined owner for the shared macro source and pinned W26 roles.
    package convenience init(sharedMathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                            physicalRoleData: Data, decorationRoleData: Data,
                            sharedProfile: LayoutProfile = .openTypeMacroSharedV1) throws {
        guard sharedProfile == .openTypeMacroSharedV1 || sharedProfile == .openTypeMacroSharedV3 || sharedProfile == .openTypeMacroSharedV4 || sharedProfile == .openTypeMacroSharedV5 || sharedProfile == .openTypeMacroSharedV6 || sharedProfile == .openTypeMacroSharedV7 || sharedProfile == .openTypeMacroSharedV8 || (sharedProfile == .openTypeMacroSharedV9 || (sharedProfile == .openTypeMacroSharedV10 || (sharedProfile == .openTypeMacroSharedV11 || (sharedProfile == .openTypeMacroSharedV12 || (sharedProfile == .openTypeMacroSharedV13 || (sharedProfile == .openTypeMacroSharedV14 || sharedProfile == .openTypeMacroSharedV15)))))) else { throw ContractError.invalid("Unselected shared math/text profile") }
        try self.init(mathData: sharedMathData, textData: textData, nominalSize: nominalSize,
                      profile: sharedProfile, physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData)
    }

    private init(mathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                 profile: LayoutProfile, physicalRoleData: Data?, decorationRoleData: Data?) throws {
        guard Set(textData.keys) == Set(OpenTypeTextFace.allCases), nominalSize.value > 0 else {
            throw ContractError.invalid("Combined owner requires four exact text faces and a positive size")
        }
        let identity: OpenTypeMathResourceIdentity = try (profile == .openTypeMacroSharedV1 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))) ? OpenTypeW26DotlessContract.resources : .stixW24()
        let mathOwner = try OpenTypeFontProvider(data: mathData, identity: identity, profile: profile,
                                                physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData)
        do {
            var selected: [OpenTypeTextFace: OpenTypeStyledTextShaper] = [:]
            for face in OpenTypeTextFace.allCases {
                selected[face] = try OpenTypeStyledTextShaper(data: textData[face]!, face: face, pointSize: nominalSize.value)
            }
            closure = try FontClosure(resolution: (profile == .openTypeMacroSharedV1 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))) ? .openTypeSharedMathText(identity) : .openTypeMathText(identity),
                fonts: [identity.font] + OpenTypeTextFace.allCases.map { try $0.resource() }, stage: .observed)
            math = mathOwner; shapers = selected; size = nominalSize; thread = pthread_self()
        } catch { try? mathOwner.close(); throw error }
    }

    package func performShared<Value: Sendable>(token: RequestToken, compilation: AuthenticatedMacroCompilation,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard (compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || compilation.request.selection == .sharedV5 || compilation.request.selection == .sharedV6 || compilation.request.selection == .sharedV7 || compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15))))))), pthread_equal(thread, pthread_self()) != 0,
              !closed, active == nil, math.profile == compilation.request.selection.openTypeProfile else {
            throw ContractError.invalid("Shared combined owner requires its current source and physical thread")
        }
        return try math.performMacro(token: token, compilation: compilation, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    package func perform<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active == nil else {
            throw ContractError.invalid("Closed or reentrant combined text owner")
        }
        return try math.performText(token: token, compilation: compilation, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    /// Select the separately authenticated V3 accent request gate.
    package func performAccent<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active == nil else {
            throw ContractError.invalid("Closed or reentrant combined text owner")
        }
        return try math.performAccentText(token: token, compilation: compilation, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    /// Enter a separately authenticated V4 expanded source request.
    package func performExpanded<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active == nil else {
            throw ContractError.invalid("Closed or reentrant combined text owner")
        }
        return try math.performExpandedText(token: token, compilation: compilation, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    package func shape(_ projection: TextOpenTypeStyledProjection) throws -> PreparedOpenTypeStyledText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active, let mathRequest = activeMath, let token = activeToken,
              projection.compilation.notation == request.notation else { throw ContractError.invalid("Shaping needs its current authenticated source") }
        try math.requestGate.validate(mathRequest, token: token)
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], leaves: [(NodeID, SourceSpan, String, TextStyleIntent)] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shaped text node") }
            if case .mathTransition = node.textIntent { throw ContractError.invalid("Mixed math shaping is not selected") }
            if case .accent = node.textIntent { throw ContractError.invalid("Text accent shaping is not selected") }
            if case .leaf(let kind, let span, let text) = node.textIntent {
                guard let atom = atoms[id], let style = atom.textStyle,
                      kind == .ordinary || kind == .space,
                      text.utf8.count == 1, let c = text.utf8.first, (32...126).contains(c) else {
                    throw ContractError.invalid("Text leaf outside finite ASCII shaping")
                }
                leaves.append((id, span, text, style))
            } else if case .atom = node.kind {
                throw ContractError.invalid("Math atom is not a selected text run")
            }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else {
                throw ContractError.limitExceeded("Text shaping traversal")
            }
            pending.append(contentsOf: node.kind.children.reversed())
        }
        guard let style = leaves.first?.3, !leaves.isEmpty, leaves.allSatisfy({ $0.3 == style }),
              style.family == nil || style.family == .roman, style.inheritedMathFont == nil else {
            throw ContractError.invalid("Text shaping requires one selected roman style")
        }
        let face: OpenTypeTextFace = style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold)
                                                           : (style.shape == .italic ? .italic : .regular)
        guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected text face") }
        let run = try shaper.shape(leaves.map(\.2).joined())
        let starts = Array(Set(run.glyphs.map(\.utf16Index))).sorted()
        guard starts.first == 0, run.glyphs.count <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete or over-budget shaped clusters")
        }
        let glyphs = try run.glyphs.map { item -> PreparedOpenTypeStyledText.Glyph in
            guard let index = starts.firstIndex(of: item.utf16Index) else { throw ContractError.invalid("Missing cluster index") }
            let end = index + 1 < starts.count ? starts[index + 1] : leaves.count
            guard item.utf16Index < end, end <= leaves.count else { throw ContractError.invalid("Invalid cluster extent") }
            let cluster = leaves[item.utf16Index..<end]
            return .init(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: cluster.map(\.0), spans: cluster.map(\.1))
        }
        return .init(compilation: projection.compilation, mathRequest: mathRequest, request: request,
                     token: token, owner: math.metrics.ownerIdentity, face: run.face.id, glyphs: glyphs, advance: run.width)
    }

    /// The initial native accent route selects one literal text base. Core Text
    /// supplies actual STIX positioning; this is not a KaTeX geometry claim.
    package func shapeAccent(_ compilation: AuthenticatedTextCompilation) throws -> PreparedOpenTypeStyledText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active,
              let mathRequest = activeMath, let token = activeToken,
              compilation.request.selection == .inlineTextV3,
              compilation.notation == request.notation else {
            throw ContractError.invalid("Accent shaping needs its active V3 source")
        }
        try math.requestGate.validate(mathRequest, token: token)
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, TextStyleIntent?)] = [(request.notation.draft.root, nil)]
        var selected: (NodeID, NodeID, SourceSpan, SourceSpan, SourceSpan, UInt32, TextStyleIntent, TextAccentCommand)?
        while let (id, inherited) = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing accent owner node") }
            var style = inherited
            if case .scope(_, _, _, let effective) = node.textIntent { style = effective }
            if case .mathTransition = node.textIntent { throw ContractError.invalid("Mixed accent math is unselected") }
            if case .accent(let command, let commandSpan, let argumentSpan) = node.textIntent {
                guard selected == nil, case .group(let baseID) = node.kind, let base = nodes[baseID],
                      case .leaf(.ordinary, let baseSpan, let text) = base.textIntent,
                      text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                      let style, (style.family == nil || style.family == .roman), style.inheritedMathFont == nil else {
                    throw ContractError.invalid("Accent source is outside the single-base text selection")
                }
                selected = (id, baseID, commandSpan, argumentSpan, baseSpan, scalar.value, style, command)
                continue
            }
            if case .atom = node.kind { throw ContractError.invalid("Additional text or math is not selected") }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else {
                throw ContractError.limitExceeded("Accent source traversal")
            }
            for child in node.kind.children.reversed() { pending.append((child, style)) }
        }
        guard let selected else { throw ContractError.invalid("No authenticated text accent") }
        let (accentID, baseID, commandSpan, argumentSpan, baseSpan, scalar, style, command) = selected
        let face: OpenTypeTextFace = style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold)
                                                           : (style.shape == .italic ? .italic : .regular)
        guard let shaper = shapers[face] else { throw ContractError.invalid("Missing accent text face") }
        let run = try shaper.shapeAccent(base: scalar, command: command)
        guard run.glyphs.count <= request.notation.budgets.drawOperations else { throw ContractError.limitExceeded("Accent glyph output") }
        let glyphs = run.glyphs.map { item in
            PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [baseID, accentID],
                spans: [baseSpan, commandSpan, argumentSpan])
        }
        return .init(compilation: compilation, mathRequest: mathRequest, request: request, token: token,
                     owner: math.metrics.ownerIdentity, face: run.face.id, glyphs: glyphs, advance: run.width)
    }

    /// Prepares independent same-style sibling runs and text accents while
    /// leaving mathematical atoms for the shared OpenType geometry worker.
    package func prepareMixed(_ projection: TextOpenTypeStyledProjection) throws -> PreparedOpenTypeMixedText {
        guard projection.scope == .legacy else { throw ContractError.invalid("Mixed text requires its matching projection scope") }
        return try prepareMixed(projection, expanded: false, allowEmpty: false)
    }
    /// New explicit selection; old preparation stays finite and unchanged.
    package func prepareExpanded(_ projection: TextOpenTypeStyledProjection) throws -> PreparedOpenTypeMixedText {
        guard projection.scope == .legacy else { throw ContractError.invalid("Expanded text requires its matching projection scope") }
        return try prepareMixed(projection, expanded: true, allowEmpty: false)
    }
    /// Explicitly selects the separately projected ruled-fraction/empty composition.
    package func prepareMixedWithRuledFractions(_ projection: TextOpenTypeStyledProjection) throws -> PreparedOpenTypeMixedText {
        guard projection.scope == .ruledFractionsAndEmptyV1, projection.compilation.request.selection == .inlineTextV3 else {
            throw ContractError.invalid("Ruled-fraction text requires the explicit V3 projection")
        }
        return try prepareMixed(projection, expanded: false, allowEmpty: true)
    }
    /// Exact V4 expanded composition; the prior expanded and V3 paths remain closed.
    package func prepareExpandedWithRuledFractions(_ projection: TextOpenTypeStyledProjection) throws -> PreparedOpenTypeMixedText {
        guard projection.scope == .expandedRuledFractionsAndEmptyV1,
              projection.compilation.request.selection == .inlineTextV4 else {
            throw ContractError.invalid("Expanded ruled-fraction text requires the explicit V4 projection")
        }
        return try prepareMixed(projection, expanded: true, allowEmpty: true)
    }
    private func prepareMixed(_ projection: TextOpenTypeStyledProjection, expanded: Bool, allowEmpty: Bool) throws -> PreparedOpenTypeMixedText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active,
              let mathRequest = activeMath, let token = activeToken,
              projection.compilation.notation == request.notation else {
            throw ContractError.invalid("Mixed text needs its current authenticated source")
        }
        try math.requestGate.validate(mathRequest, token: token)
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], covered = Set<NodeID>()
        var runs: [PreparedOpenTypeMixedText.Run] = []
        func selectedFace(_ style: TextStyleIntent) throws -> OpenTypeTextFace {
            guard (style.family == nil || style.family == .roman), style.inheritedMathFont == nil else {
                throw ContractError.invalid("Unselected mixed text family")
            }
            return style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold)
                                         : (style.shape == .italic ? .italic : .regular)
        }
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing mixed source node") }
            if case .accent(let command, let commandSpan, let argumentSpan) = node.textIntent {
                guard (projection.compilation.request.selection == .inlineTextV3 || (expanded && projection.compilation.request.selection == .inlineTextV4)),
                      case .group(let baseID) = node.kind, let base = nodes[baseID],
                      case .leaf(.ordinary, let baseSpan, let text) = base.textIntent,
                      text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                      let style = atoms[baseID]?.textStyle else { throw ContractError.invalid("Unselected mixed accent") }
                let face = try selectedFace(style)
                guard let shaper = shapers[face], covered.insert(baseID).inserted else { throw ContractError.invalid("Duplicate accent source") }
                if command == .circled && expanded {
                    let baseRun = try shaper.shapeTextRun(text)
                    let circle = try math.metrics.glyph(for: 0x25ef)
                    func points(_ value: FontDesignUnits) throws -> Double { try math.metrics.data.points(value, at: size).value }
                    let width = max(baseRun.width, try points(circle.advance))
                    let circleX = (width - (try points(circle.advance))) / 2
                    let baseX = (width - baseRun.width) / 2
                    let ink = baseRun.glyphs.filter { $0.inkWidth > 0 && $0.inkHeight > 0 }
                    guard !ink.isEmpty else { throw ContractError.invalid("Circled base has no observed ink") }
                    let bottom = ink.map { $0.y + $0.inkY }.min()!, top = ink.map { $0.y + $0.inkY + $0.inkHeight }.max()!
                    let circleY = (bottom + top) / 2 - ((try points(circle.inkY)) + (try points(circle.inkHeight)) / 2)
                    var glyphs = baseRun.glyphs.map { item in
                        PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x + baseX, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [baseID, id], spans: [baseSpan, commandSpan, argumentSpan])
                    }
                    glyphs.append(.init(glyph: circle.glyph, x: circleX, y: circleY,
                        inkX: try points(circle.inkX), inkY: try points(circle.inkY), inkWidth: try points(circle.inkWidth),
                        inkHeight: try points(circle.inkHeight), nodes: [id,baseID], spans: [commandSpan,argumentSpan,baseSpan], font: math.metrics.identity.font.id))
                    runs.append(.init(owner: id, covered: [id], face: baseRun.face.id, glyphs: glyphs, advance: width))
                } else {
                    let shaped = try expanded ? shaper.shapeExpandedAccent(base: scalar.value, command: command)
                        : shaper.shapeAccent(base: scalar.value, command: command)
                    let glyphs = shaped.glyphs.map { item in
                        PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [baseID, id], spans: [baseSpan, commandSpan, argumentSpan])
                    }
                    runs.append(.init(owner: id, covered: [id], face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
                }
                continue
            }
            if case .row(let children) = node.kind {
                var offset = 0
                while offset < children.count {
                    let first = children[offset]
                    guard let leaf = nodes[first], case .leaf(let kind, let span, let text) = leaf.textIntent,
                          kind == .ordinary || kind == .space, let style = atoms[first]?.textStyle else { offset += 1; continue }
                    var group: [(NodeID, SourceSpan, String)] = [(first, span, text)]
                    offset += 1
                    while offset < children.count, let next = nodes[children[offset]],
                          case .leaf(let nextKind, let nextSpan, let nextText) = next.textIntent,
                          nextKind == .ordinary || nextKind == .space, atoms[next.id]?.textStyle == style {
                        group.append((next.id, nextSpan, nextText)); offset += 1
                    }
                    guard group.allSatisfy({ $0.2.utf16.count == 1 }), group.count <= 1024,
                          group.allSatisfy({ covered.insert($0.0).inserted }) else {
                        throw ContractError.invalid("Invalid or duplicated mixed text run")
                    }
                    let face = try selectedFace(style)
                    guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected text face") }
                    let shaped = try expanded && projection.compilation.request.selection == .inlineTextV4
                        ? shaper.shapeExpandedText(group.map(\.2).joined()) : shaper.shapeTextRun(group.map(\.2).joined())
                    let starts = Array(Set(shaped.glyphs.map(\.utf16Index))).sorted()
                    guard starts.first == 0 else { throw ContractError.invalid("Missing initial shaped cluster") }
                    let glyphs = try shaped.glyphs.map { item -> PreparedOpenTypeStyledText.Glyph in
                        guard let i = starts.firstIndex(of: item.utf16Index) else { throw ContractError.invalid("Missing shaped cluster") }
                        let end = i + 1 < starts.count ? starts[i + 1] : group.count
                        guard item.utf16Index < end, end <= group.count else { throw ContractError.invalid("Invalid shaped cluster bounds") }
                        let cluster = group[item.utf16Index..<end]
                        return .init(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: cluster.map(\.0), spans: cluster.map(\.1))
                    }
                    runs.append(.init(owner: first, covered: group.map(\.0), face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
                }
            }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else { throw ContractError.limitExceeded("Mixed traversal") }
            pending.append(contentsOf: node.kind.children.reversed())
        }
        let allText = Set(projection.atoms.filter { $0.textStyle != nil }.map(\.nodeID))
        guard covered == allText, (allowEmpty || !runs.isEmpty), runs.count <= request.notation.budgets.nodes,
              runs.reduce(0, { $0 + $1.glyphs.count }) <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete or over-budget mixed source preparation")
        }
        expandedFonts = expanded
        return .init(compilation: projection.compilation, mathRequest: mathRequest, request: request,
                     token: token, owner: math.metrics.ownerIdentity, runs: runs, expanded: expanded, scope: projection.scope)
    }

    package func prepareShared(_ projection: SharedOpenTypeTextProjection) throws -> PreparedOpenTypeSharedText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active,
              let mathRequest = activeMath, let token = activeToken,
              (math.profile == .openTypeMacroSharedV1 || (math.profile == .openTypeMacroSharedV3 || (math.profile == .openTypeMacroSharedV4 || (math.profile == .openTypeMacroSharedV5 || (math.profile == .openTypeMacroSharedV6 || (math.profile == .openTypeMacroSharedV7 || (math.profile == .openTypeMacroSharedV8 || (math.profile == .openTypeMacroSharedV9 || (math.profile == .openTypeMacroSharedV10 || (math.profile == .openTypeMacroSharedV11 || (math.profile == .openTypeMacroSharedV12 || (math.profile == .openTypeMacroSharedV13 || (math.profile == .openTypeMacroSharedV14 || math.profile == .openTypeMacroSharedV15))))))))))))),
              projection.compilation.request.selection.openTypeProfile == math.profile, projection.compilation.notation == request.notation else {
            throw ContractError.invalid("Shared shaping requires its current authenticated source and owner")
        }
        try math.requestGate.validate(mathRequest, token: token)
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], covered = Set<NodeID>(), runs: [PreparedOpenTypeMixedText.Run] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text source node") }
            if case .row(let children) = node.kind {
                var offset = 0
                while offset < children.count {
                    let first = children[offset]
                    guard let leaf = nodes[first], let content = leaf.textIntent?.leafContent,
                          content.kind == .ordinary || content.kind == .space, atoms[first]?.textStyle != nil else { offset += 1; continue }
                    var group: [(NodeID, [SourceSpan], String)] = [(first, content.spans, content.logicalText)]; offset += 1
                    while offset < children.count, let next = nodes[children[offset]],
                          let nextContent = next.textIntent?.leafContent,
                          nextContent.kind == .ordinary || nextContent.kind == .space, atoms[next.id]?.textStyle == atoms[first]?.textStyle {
                        group.append((next.id, nextContent.spans, nextContent.logicalText)); offset += 1
                    }
                    guard group.count <= 1024, group.allSatisfy({ $0.2.utf16.count == 1 }),
                          group.allSatisfy({ covered.insert($0.0).inserted }) else { throw ContractError.invalid("Invalid shared text run") }
                    guard let style = atoms[first]?.textStyle, (style.family == nil || style.family == .roman), style.inheritedMathFont == nil else {
                        throw ContractError.invalid("Unselected shared text family")
                    }
                    let face: OpenTypeTextFace = style.weight == .bold ? (style.shape == .italic ? .boldItalic : .bold)
                        : (style.shape == .italic ? .italic : .regular)
                    guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected shared text face") }
                    let shaped = try (projection.compilation.request.selection == .sharedV12 || (projection.compilation.request.selection == .sharedV13 || (projection.compilation.request.selection == .sharedV14 || projection.compilation.request.selection == .sharedV15)))
                        ? shaper.shapeSharedV12Text(group.map(\.2).joined())
                        : projection.compilation.request.selection == .sharedV11
                        ? shaper.shapeSharedV11Text(group.map(\.2).joined())
                        : projection.compilation.request.selection == .sharedV10
                        ? shaper.shapeSharedV10Text(group.map(\.2).joined())
                        : projection.compilation.request.selection == .sharedV9
                        ? shaper.shapeSharedV9Text(group.map(\.2).joined())
                        : projection.compilation.request.selection == .sharedV8
                            ? shaper.shapeSharedV8Text(group.map(\.2).joined())
                        : (projection.compilation.request.selection == .sharedV6 || projection.compilation.request.selection == .sharedV7)
                            ? shaper.shapeExpandedText(group.map(\.2).joined()) : shaper.shapeTextRun(group.map(\.2).joined())
                    let starts = Array(Set(shaped.glyphs.map(\.utf16Index))).sorted()
                    guard starts.first == 0 else { throw ContractError.invalid("Missing shared initial text cluster") }
                    let glyphs = try shaped.glyphs.map { item -> PreparedOpenTypeStyledText.Glyph in
                        guard let i = starts.firstIndex(of: item.utf16Index) else { throw ContractError.invalid("Missing shared text cluster") }
                        let end = i + 1 < starts.count ? starts[i + 1] : group.count
                        guard item.utf16Index < end, end <= group.count else { throw ContractError.invalid("Invalid shared cluster bounds") }
                        let cluster = group[item.utf16Index..<end]
                        var retained = 0
                        for entry in cluster {
                            guard retained <= request.notation.budgets.drawOperations,
                                  entry.1.count <= request.notation.budgets.drawOperations - retained else {
                                throw ContractError.limitExceeded("shared text cluster contributors")
                            }
                            retained += entry.1.count
                        }
                        return .init(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: cluster.map(\.0), spans: cluster.flatMap(\.1))
                    }
                    runs.append(.init(owner: first, covered: group.map(\.0), face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
                }
            }
            guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else { throw ContractError.limitExceeded("shared text traversal") }
            pending.append(contentsOf: node.kind.children.reversed())
        }
        let expected = Set(projection.atoms.filter { $0.textStyle != nil }.map(\.nodeID))
        guard covered == expected, !runs.isEmpty, runs.reduce(0, { $0 + $1.glyphs.count }) <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete shared text source preparation")
        }
        expandedFonts = true
        return .init(compilation: projection.compilation, mathRequest: mathRequest, request: request,
                     token: token, owner: math.metrics.ownerIdentity, runs: runs)
    }

    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active != nil, let current = activeMath else {
            throw ContractError.invalid("Native combined font access requires an active request")
        }
        try math.requestGate.validate(current)
        if id == math.metrics.identity.font.id { return try math.withVerifiedFont(id, pointSize: pointSize, body: body) }
        for (face, owner) in shapers where try face.resource().id == id {
            if pointSize == size { return try owner.withVerifiedFont(pointSize: pointSize, body: body) }
            let allowed = try [MathStyle.script, .scriptScript].map { try math.metrics.size(for: $0, nominal: size) }
            guard expandedFonts, allowed.contains(pointSize) else { throw ContractError.invalid("Unselected scaled text font") }
            return try owner.withScaledFont(pointSize: pointSize, body: body)
        }
        throw ContractError.invalid("Unknown combined font")
    }

    package func close() throws {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active == nil else {
            throw ContractError.invalid("Invalid combined owner close")
        }
        for shaper in shapers.values { try shaper.close() }
        try math.close(); closed = true
    }
}
