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
    private let mathFace: OpenTypeMathFace
    private let size: DrawingPoints
    private var active: LayoutRequest?
    private var activeMath: LayoutRequest?
    private var activeToken: RequestToken?
    private var expandedFonts = false
    private var closed = false

    /// Explicit combined owner for the shared macro source and pinned W26 roles.
    package convenience init(sharedMathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                            physicalRoleData: Data, decorationRoleData: Data,
                            sharedProfile: LayoutProfile = .openTypeMacroSharedV15, face: OpenTypeMathFace = .stixTwo) throws {
        guard (sharedProfile == .openTypeMacroSharedV15) else { throw ContractError.invalid("Unselected shared math/text profile") }
        try self.init(mathData: sharedMathData, textData: textData, nominalSize: nominalSize,
                      profile: sharedProfile, physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData, face: face)
    }

    private init(mathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                 profile: LayoutProfile, physicalRoleData: Data?, decorationRoleData: Data?, face mathFace: OpenTypeMathFace) throws {
        guard Set(textData.keys) == Set(mathFace.textFaces), nominalSize.value > 0 else {
            throw ContractError.invalid("Combined owner requires the math face's exact text faces and a positive size")
        }
        self.mathFace = mathFace
        let identity: OpenTypeMathResourceIdentity = try (profile == .openTypeMacroSharedV15) ? OpenTypeMathResourceIdentity.w26Dotless(mathFace) : .w24(mathFace)
        let mathOwner = try OpenTypeFontProvider(data: mathData, identity: identity, profile: profile,
                                                physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData)
        do {
            var selected: [OpenTypeTextFace: OpenTypeStyledTextShaper] = [:]
            for face in mathFace.textFaces {
                selected[face] = try OpenTypeStyledTextShaper(data: textData[face]!, face: face, pointSize: nominalSize.value)
            }
            closure = try FontClosure(resolution: (profile == .openTypeMacroSharedV15) ? .openTypeSharedMathText(identity) : .openTypeMathText(identity),
                fonts: [identity.font] + mathFace.textFaces.map { try $0.resource() }, stage: .observed)
            math = mathOwner; shapers = selected; size = nominalSize; thread = pthread_self()
        } catch { try? mathOwner.close(); throw error }
    }

    package func performShared<Value: Sendable>(token: RequestToken, compilation: AuthenticatedMacroCompilation,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        try performShared(token: token, notation: compilation.notation, profile: compilation.request.selection.openTypeProfile, body: body)
    }

    package func performShared<Value: Sendable>(token: RequestToken, notation: ValidatedNotationDocument, profile: LayoutProfile,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard pthread_equal(thread, pthread_self()) != 0,
              !closed, active == nil, math.profile == profile else {
            throw ContractError.invalid("Shared combined owner requires its current source and physical thread")
        }
        return try math.performNotation(token: token, notation: notation, profile: profile, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: notation, profile: profile,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    package func prepareShared(_ projection: SharedOpenTypeTextProjection) throws -> PreparedOpenTypeSharedText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active,
              let mathRequest = activeMath, let token = activeToken,
              (math.profile == .openTypeMacroSharedV15),
              projection.profile == math.profile, projection.notation == request.notation else {
            throw ContractError.invalid("Shared shaping requires its current authenticated source and owner")
        }
        try math.requestGate.validate(mathRequest, token: token)
        let nodes = Dictionary(uniqueKeysWithValues: request.notation.draft.nodes.map { ($0.id, $0) })
        let atoms = Dictionary(uniqueKeysWithValues: projection.atoms.map { ($0.nodeID, $0) })
        var pending = [request.notation.draft.root], covered = Set<NodeID>(), runs: [PreparedOpenTypeMixedText.Run] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text source node") }
            // A text accent shapes its one base letter with the combining mark,
            // so the face positions the mark.
            if case .accent(let command, _, _) = node.textIntent, case .group(let child) = node.kind,
               let leaf = nodes[child], let content = leaf.textIntent?.leafContent, content.kind == .ordinary,
               content.logicalText.unicodeScalars.count == 1, let base = content.logicalText.unicodeScalars.first?.value {
                guard let style = atoms[child]?.textStyle, style.inheritedMathFont == nil else {
                    throw ContractError.invalid("Unselected shared text family")
                }
                let face = try OpenTypeTextFace.selecting(style, math: mathFace)
                guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected shared text face") }
                guard covered.insert(child).inserted, content.spans.count <= request.notation.budgets.drawOperations else {
                    throw ContractError.invalid("Invalid shared text accent")
                }
                if command == .circled {
                    // \textcircled centres the base letter in the math face's large circle.
                    let baseRun = try shaper.shapeSharedV12Text(content.logicalText)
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
                            inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [child], spans: content.spans)
                    }
                    glyphs.append(.init(glyph: circle.glyph, x: circleX, y: circleY,
                        inkX: try points(circle.inkX), inkY: try points(circle.inkY), inkWidth: try points(circle.inkWidth),
                        inkHeight: try points(circle.inkHeight), nodes: [child], spans: content.spans, font: math.metrics.identity.font.id))
                    runs.append(.init(owner: child, covered: [child], face: baseRun.face.id, glyphs: glyphs, advance: width))
                    continue
                }
                let shaped = try shaper.shapeExpandedAccent(base: base, command: command)
                let glyphs = shaped.glyphs.map { item in
                    PreparedOpenTypeStyledText.Glyph(glyph: item.id, x: item.x, y: item.y, inkX: item.inkX, inkY: item.inkY,
                        inkWidth: item.inkWidth, inkHeight: item.inkHeight, nodes: [child], spans: content.spans)
                }
                runs.append(.init(owner: child, covered: [child], face: shaped.face.id, glyphs: glyphs, advance: shaped.width))
            }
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
                    guard let style = atoms[first]?.textStyle, style.inheritedMathFont == nil else {
                        throw ContractError.invalid("Unselected shared text family")
                    }
                    let face = try OpenTypeTextFace.selecting(style, math: mathFace)
                    guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected shared text face") }
                    let shaped = try shaper.shapeSharedV12Text(group.map(\.2).joined())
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
        // Text that holds only math, as in \text{$x$}, has no text run.
        guard covered == expected, !runs.isEmpty || expected.isEmpty,
              runs.reduce(0, { $0 + $1.glyphs.count }) <= request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Incomplete shared text source preparation")
        }
        expandedFonts = true
        return .init(notation: projection.notation, profile: projection.profile, mathRequest: mathRequest, request: request,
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
