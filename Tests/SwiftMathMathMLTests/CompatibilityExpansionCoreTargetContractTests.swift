import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

// M07's one new file: B aa0d51bb854503356fd8737095dbab910c3fe538 + E18
// named activation on shared 9308f3c. No edits to the five historical checkers.
// These first checks cover logical/projection boundaries and old selections.
// They do NOT execute native processing or implement the pending K1/K2 target.
private enum M07Logical {
    static func compile(_ source: String, id: String, mode: MathMode,
                        registry: RegistrySnapshot) throws -> (CompileRequest, CompileOutcome) {
        let request = try CompileRequest(sources: .init(primary: .init(
            key: .init(documentID: "M07." + id + "." + mode.rawValue, revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
        return (request, try TeXCompiler(registry: registry).compile(request))
    }

    static func document(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = outcome else {
            throw M02RuleError(description: "Expected actual source compilation")
        }
        return doc
    }

    static func exported(_ outcome: CoreExportOutcome) throws -> CoreExportBundle {
        guard case .exported(let bundle) = outcome else {
            throw M02RuleError(description: "Expected valid logical Core independent of native availability")
        }
        return bundle
    }

    static func children(_ owner: M02XMLNode) -> [String] {
        var stack = Array(owner.children.reversed()), ids: [String] = []
        while let node = stack.popLast() {
            if let id = node.attributes["data-node"] { ids.append(id) }
            else { stack.append(contentsOf: node.children.reversed()) }
        }
        return ids
    }

    // Independent tree/origin/Core closure rules, not an expansion of M02's
    // frozen XML target and not a claim of browser or full Core conformance.
    static func audit(_ bundle: CoreExportBundle, original: ValidatedNotationDocument) throws {
        try m02Require(InspectionEncoding.encode(bundle.notation) == InspectionEncoding.encode(original),
                       "Core retains the complete original validated notation")
        try m02Require(bundle.coreSnapshot == .candidate2025 && bundle.css.isEmpty
                       && bundle.resourceDependencies.isEmpty, "Logical target/resource closure")
        let root = try M02XML.parse(bundle.markup)
        try m02Require(root.name == "math" && root.children.map(\.name) == ["semantics"], "Core envelope")
        let semantics = root.children[0]
        try m02Require(semantics.children.count == 2 && semantics.children[1].name == "annotation",
                       "One presentation subtree followed by inert source annotation")
        try m02Require(semantics.children[1].attributes["encoding"] == "application/x-tex",
                       "Inert original TeX annotation encoding")
        try m02Require(semantics.children[1].text.utf8.elementsEqual(original.draft.sources.primary.text.utf8),
                       "Exact original source UTF8, including empty arguments and control spellings")
        try m02Require(root.attributes["display"] == (original.draft.mode == .display ? "block" : "inline")
                       && root.attributes["data-registry"] == original.draft.registry.revision
                       && root.attributes["data-registry-sha256"] == original.draft.registry.digest.hex,
                       "Original logical mode/registry")
        let linked = root.all.filter { $0.attributes["data-node"] != nil }
        try m02Require(root.all.count <= original.budgets.drawOperations
                       && bundle.markup.utf8.count <= 8_388_608, "Complete generated element/output budgets")
        try m02Require(linked.count == original.draft.nodes.count
                       && Set(linked.compactMap { $0.attributes["data-node"] }).count == linked.count,
                       "Exactly one linked identity per original semantic node")
        for node in original.draft.nodes {
            guard let element = linked.first(where: { $0.attributes["data-node"] == String(node.id.rawValue) }),
                  let encoded = element.attributes["data-origin"] else {
                throw M02RuleError(description: "Missing original node/origin")
            }
            let origin = try JSONDecoder().decode(NotationOrigin.self, from: Data(encoded.utf8))
            try m02Require(InspectionEncoding.encode(origin) == InspectionEncoding.encode(node.origin),
                           "Exact original node provenance, no reconstructed source")
            try original.draft.sources.validate(origin)
            try m02Require(children(element) == node.kind.children.map { String($0.rawValue) },
                           "Each original child has one owner in original order")
        }
        let physicalAttributes: Set<String> = ["data-glyph", "data-glyph-id", "data-font-sha256",
            "data-native-x", "data-native-y", "data-math-axis", "data-point-size", "data-rule-rectangle"]
        for element in semantics.children[0].all {
            try m02Require(physicalAttributes.isDisjoint(with: element.attributes.keys),
                           "No physical backend placement/identity attributes in logical Core")
            if M02XML.tokenNames.contains(element.name) {
                try m02Require(!element.text.unicodeScalars.contains {
                    (0xE000...0xF8FF).contains($0.value) || (0xF0000...0xFFFFD).contains($0.value)
                        || (0x100000...0x10FFFD).contains($0.value)
                }, "No native PUA in logical token text")
            }
            if let arity = ["mfrac": 2, "msub": 2, "msup": 2, "msubsup": 3,
                            "mover": 2, "munder": 2, "munderover": 3][element.name] {
                try m02Require(element.children.count == arity, "Finite structural child arity")
            }
        }
    }

    static func failure(_ operation: () throws -> Void) throws -> OpenTypeProjectionFailure {
        do { try operation() }
        catch let error as OpenTypeProjectionFailure { return error }
        throw M02RuleError(description: "Expected a typed OpenType semantic rejection")
    }

    static func anyFailure(_ operation: () throws -> Void) throws -> String {
        do { try operation() }
        catch { return String(describing: error) }
        throw M02RuleError(description: "Expected invalid projection to be rejected")
    }

    static func attributed(_ failure: OpenTypeProjectionFailure, in doc: ValidatedNotationDocument) throws {
        guard let id = failure.nodeID, let node = doc.draft.nodes.first(where: { $0.id == id }) else {
            throw M02RuleError(description: "Semantic node rejection must retain a real original nodeID")
        }
        try m02Require(!node.origin.spans.isEmpty, "Original node has source attribution available to observer")
        try doc.draft.sources.validate(node.origin)
    }

    static func failureRecord(_ failure: OpenTypeProjectionFailure,
                              in doc: ValidatedNotationDocument) throws -> [String: Any] {
        let original = failure.nodeID.flatMap { id in doc.draft.nodes.first { $0.id == id } }
        return ["code": failure.code.rawValue, "message": failure.message,
                "nodeID": failure.nodeID.map { $0.rawValue as Any } ?? NSNull(),
                // Available source provenance is a derived join, not an E
                // observer Diagnostic or a retroactive E17 attribution.
                "availableOriginalOrigin": try original.map { try m02JSON($0.origin) } ?? NSNull()]
    }
}

private struct M07SourceLedger {
    let directory: URL
    var rows: [[String: Any]] = []

    init(_ lane: String) throws {
        guard let selected = ProcessInfo.processInfo.environment["RHOE_M07_EVIDENCE_DIR"] else {
            throw M02RuleError(description: "Set fresh owned RHOE_M07_EVIDENCE_DIR for M07 checks")
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let allowed = repo.appendingPathComponent("Research/MathML/M07/Evidence").standardizedFileURL.path + "/"
        let base = URL(fileURLWithPath: selected).standardizedFileURL
        try m02Require(base.path.hasPrefix(allowed), "M07 evidence stays in exact owned research tree")
        directory = base.appendingPathComponent(lane)
        try m02Require(!FileManager.default.fileExists(atPath: directory.path), "Never overwrite an attempt")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    mutating func record(_ id: String, _ observed: [String: Any], check: () throws -> Void) throws {
        var row = observed
        row["id"] = id; row["native"] = "notRun"; row["browser"] = "notRun"
        row["CoreAfterNative"] = "notRun"
        var problem: (any Error)?
        do { try check(); row["assertion"] = "passed" }
        catch { problem = error; row["assertion"] = "failed"; row["failure"] = String(describing: error) }
        rows.append(row)
        let data = try JSONSerialization.data(withJSONObject: [
            "kind": "M07 source/Core/projection-only operation; no native processing",
            "rows": rows], options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: directory.appendingPathComponent("outcomes.json"))
        if let problem { throw problem }
    }
}

@Suite(.serialized)
struct CompatibilityExpansionCoreTargetContractTests {
    @Test func ordinaryFractionProjectionRetainsLogicalCoreAndOriginalTree() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        let projector = OpenTypeSemanticProjector()
        let sources = [#"\frac{x}{y}"#, #"\dfrac{x}{y}"#, #"\tfrac{x}{y}"#,
            #"\frac{\frac{x}{y}}{z}"#, #"\frac{}{x}"#, #"\frac{x}{}"#, #"\frac{}{}"#,
            #"x^{\dfrac{a}{b}}"#, #"{\scriptstyle\frac{x}{y}}"#,
            #"{\scriptscriptstyle\tfrac{x}{y}}"#, #"\frac{x_i^2}{y_j^3}"#]
        var ledger = try M07SourceLedger("ordinary-fraction-logical")
        for (index, source) in sources.enumerated() { for mode in [MathMode.inline, .display] {
            let id = "ordinary-\(index)-" + mode.rawValue
            let (request, compilation) = try M07Logical.compile(source, id: id, mode: mode, registry: registry)
            let doc = try M07Logical.document(compilation), saved = try InspectionEncoding.encode(doc)
            let before = try exporter.export(doc, target: .candidate2025)
            let projection = try projector.project(doc, profile: .openTypeO2)
            let validated = try projector.validate(projection)
            // A real second Core call AFTER PROJECTION. Native is deliberately not run.
            let afterProjection = try exporter.export(doc, target: .candidate2025)
            try ledger.record(id, ["sourceCalls": 1, "CoreCalls": 2,
                "request": try m02JSON(request), "compilation": try m02JSON(compilation),
                "CoreBefore": try m02JSON(before), "projection": try m02JSON(projection),
                "CoreAfterProjection": try m02JSON(afterProjection)]) {
                try m02Require(doc.draft.sources == request.sources && doc.draft.registry == request.registry,
                               "Original source/request retained")
                let fractions = doc.draft.nodes.filter { if case .fraction = $0.kind { true } else { false } }
                try m02Require(fractions.count == (index == 3 ? 2 : 1),
                               "Actual ordinary/nested fraction structure from the fixed source")
                for fraction in fractions {
                    guard case .fraction(let numerator, let denominator, _, let bar) = fraction.kind else {
                        throw M02RuleError(description: "Expected original fraction kind")
                    }
                    try m02Require(bar && numerator != denominator, "Real default rule and separately owned original children")
                }
                if index == 6 {
                    try m02Require(projection.atoms.isEmpty && fractions.count == 1,
                                   "Fully empty fraction retains real structure with zero semantic atoms")
                }
                try m02Require(saved == InspectionEncoding.encode(projection.document)
                               && saved == InspectionEncoding.encode(doc) && validated == projection,
                               "Projection retains original document and validates without mutation")
                try m02Require(projection.profile == .openTypeO2
                               && projection.producer == "W18.B.OpenType.fractions.v1"
                               && projection.semanticMap.digest.hex == "4d0d9e0c35b6fe832a61bfc0bfe7f553b288c587a11fb0934c322ac435aaf6a2",
                               "Exact finite profile/producer/map")
                let originalAtoms = doc.draft.nodes.compactMap { n -> NodeID? in
                    if case .atom = n.kind { return n.id }; return nil
                }
                try m02Require(projection.atoms.map(\.nodeID) == originalAtoms, "Original node-array atom order")
                try m02Require(InspectionEncoding.encode(before) == InspectionEncoding.encode(afterProjection),
                               "Complete actual Core outcomes equal across projection-only boundary")
                try M07Logical.audit(M07Logical.exported(before), original: doc)
            }
        } }
    }

    @Test func semanticScalarsFollowFixedLogicalTuplesIncludingHAndGreek() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let (request, compilation) = try M07Logical.compile(#"\frac{Ah}{\alpha+\theta-12}"#,
            id: "scalar-map", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation)
        let projection = try OpenTypeSemanticProjector().project(doc, profile: .openTypeO2)
        // The frozen source selection lowers literal digits through individual
        // symbol recipes. Supporting numeric runs in a projection does not
        // promise that literal "12" is one original source atom.
        let expected: [(text: String, role: AtomRole, atomClass: AtomClass, variant: MathVariant,
                        scalars: [UInt32], range: Range<Int>, spelling: String)] = [
            ("A", .identifier, .ordinary, .italic, [0x1D434], 6..<7, "A"),
            ("h", .identifier, .ordinary, .italic, [0x210E], 7..<8, "h"),
            ("α", .identifier, .ordinary, .italic, [0x1D6FC], 10..<16, #"\alpha"#),
            ("+", .symbol, .binary, .normal, [0x2B], 16..<17, "+"),
            ("θ", .identifier, .ordinary, .italic, [0x1D703], 17..<23, #"\theta"#),
            ("−", .symbol, .binary, .normal, [0x2212], 23..<24, "-"),
            ("1", .number, .ordinary, .normal, [0x31], 24..<25, "1"),
            ("2", .number, .ordinary, .normal, [0x32], 25..<26, "2")
        ]
        var ledger = try M07SourceLedger("fixed-semantic-tuples")
        try ledger.record("fixed69-tuples", ["sourceCalls": 1, "CoreCalls": 0,
            "request": try m02JSON(request), "compilation": try m02JSON(compilation),
            "projection": try m02JSON(projection)]) {
            let originals = doc.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }
            try m02Require(originals.count == expected.count && projection.atoms.count == expected.count,
                           "Exactly eight fixed original atoms, including separate literal digits")
            try m02Require(projection.document == doc && doc.draft.sources == request.sources,
                           "Same original validated source and document")
            for index in expected.indices {
                let fixed = expected[index], node = originals[index], atom = projection.atoms[index]
                guard case .atom(let text, let role, let atomClass, let variant) = node.kind else {
                    throw M02RuleError(description: "Expected original fixed source atom")
                }
                try m02Require((node.coreText ?? text).utf8.elementsEqual(fixed.text.utf8)
                               && role == fixed.role && atomClass == fixed.atomClass && variant == fixed.variant,
                               "Fixed ordered logical text/role/class/variant, no alias regrouping")
                try m02Require(atom.nodeID == node.id && atom.scalars == fixed.scalars
                               && atom.atomClass == fixed.atomClass && atom.variant == fixed.variant,
                               "Exact original ID/order and fixed scalar tuple, independent of font cmap/glyph IDs")
                let span = try request.sources.primary.span(fixed.range)
                try m02Require(node.origin.spans == [span] && node.origin.expansions.isEmpty,
                               "Exact original literal/control-word byte span")
                try m02Require(request.sources.primary.slice(span).utf8.elementsEqual(fixed.spelling.utf8),
                               "Original alias spelling and separate digit source ownership")
            }
        }
    }

    @Test func validUniverseScalarForgeryFailsRealSemanticValidation() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let (_, compilation) = try M07Logical.compile(#"\frac{x}{y}"#, id: "forgery", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation), projector = OpenTypeSemanticProjector()
        let correct = try projector.project(doc, profile: .openTypeO2)
        try m02Require(correct.atoms.count == 2, "Fixed x/y source has two original atoms before forgery")
        var changed = correct.atoms
        let first = changed[0]
        changed[0] = try .init(nodeID: first.nodeID, scalars: [0x1D434], atomClass: first.atomClass, variant: first.variant)
        let forged = try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap,
            producer: correct.producer, atoms: changed, profile: .openTypeO2)
        let failure = try M07Logical.failure { _ = try projector.validate(forged) }
        var ledger = try M07SourceLedger("semantic-forgery")
        try ledger.record("valid-scalar-wrong-meaning", ["sourceCalls": 1, "CoreCalls": 0,
            "forged": try m02JSON(forged), "semanticFailure": try M07Logical.failureRecord(failure, in: doc)]) {
            try m02Require(failure.code == .resourceMismatch && failure.nodeID == first.nodeID,
                           "DTO shape is insufficient: real semantic mismatch names original node")
            try M07Logical.attributed(failure, in: doc)
        }
    }

    @Test func newProjectionRejectsAtomOrderCoverageAndProducerDowngrade() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let (_, compilation) = try M07Logical.compile(#"\frac{x}{y}"#, id: "order", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation)
        let correct = try OpenTypeSemanticProjector().project(doc, profile: .openTypeO2)
        try m02Require(correct.atoms.count == 2, "Fixed x/y source has two original atoms before shape controls")
        var ledger = try M07SourceLedger("projection-shape-adversaries")
        let arrays = [Array(correct.atoms.reversed()), Array(correct.atoms.dropLast()),
                      correct.atoms + [correct.atoms[0]]]
        for (index, atoms) in arrays.enumerated() {
            let error = try M07Logical.anyFailure {
                _ = try OpenTypeSemanticProjection(document: doc, semanticMap: correct.semanticMap,
                    producer: correct.producer, atoms: atoms, profile: .openTypeO2)
            }
            try ledger.record("shape-\(index)", ["sourceCalls": index == 0 ? 1 : 0, "CoreCalls": 0,
                "atomIDs": atoms.map { $0.nodeID.rawValue }, "error": error], check: {})
        }
        guard var object = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(correct)) as? [String: Any] else {
            throw M02RuleError(description: "Encoded projection must be an object")
        }
        object.removeValue(forKey: "profile")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let error = try M07Logical.anyFailure {
            _ = try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: stripped)
        }
        try ledger.record("producer-with-profile-removed", ["sourceCalls": 0, "CoreCalls": 0,
            "forgedWire": object, "error": error], check: {})
    }

    @Test func oldO1AndCorrectedO1StillRejectFractionsWithRealAttribution() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let (_, compilation) = try M07Logical.compile(#"\frac{x}{y}"#, id: "old-o1", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation), projector = OpenTypeSemanticProjector()
        var ledger = try M07SourceLedger("legacy-o1-exclusions")
        for profile in [LayoutProfile.openTypeO1, .openTypeO1V2] {
            let failure = try M07Logical.failure { _ = try projector.project(doc, profile: profile) }
            try ledger.record(profile.rawValue, ["sourceCalls": profile == .openTypeO1 ? 1 : 0,
                "CoreCalls": 0, "compilation": try m02JSON(compilation),
                "semanticFailure": try M07Logical.failureRecord(failure, in: doc)]) {
                try m02Require(failure.code == .unsupportedFeature, "Old finite structural exclusion unchanged")
                try M07Logical.attributed(failure, in: doc)
            }
        }
    }

    @Test func validCoreSurvivesNewBackendSemanticExclusions() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        let projector = OpenTypeSemanticProjector()
        var ledger = try M07SourceLedger("valid-core-semantic-unsupported")
        for (index, source) in [#"\binom{x}{y}"#, #"\sqrt{x}"#, #"\widehat{x}"#,
                                #"\begin{matrix}x\end{matrix}"#].enumerated() {
            let (_, compilation) = try M07Logical.compile(source, id: "excluded-\(index)", mode: .inline, registry: registry)
            let doc = try M07Logical.document(compilation)
            let before = try exporter.export(doc, target: .candidate2025)
            let failure = try M07Logical.failure { _ = try projector.project(doc, profile: .openTypeO2) }
            let afterRejection = try exporter.export(doc, target: .candidate2025)
            try ledger.record("excluded-\(index)", ["sourceCalls": 1, "CoreCalls": 2,
                "compilation": try m02JSON(compilation), "CoreBefore": try m02JSON(before),
                "semanticFailure": try M07Logical.failureRecord(failure, in: doc),
                "CoreAfterSemanticRejection": try m02JSON(afterRejection)]) {
                try m02Require(failure.code == .unsupportedFeature, "Finite backend exclusion, independently valid Core")
                try M07Logical.attributed(failure, in: doc)
                try M07Logical.audit(M07Logical.exported(before), original: doc)
                try m02Require(InspectionEncoding.encode(before) == InspectionEncoding.encode(afterRejection),
                               "Semantic rejection cannot erase or alter valid logical Core")
            }
        }
    }

    @Test func foreignContextKeepsGenuinelyAbsentSemanticNodeAttribution() throws {
        let registry = try RegistrySnapshot.featuresPrimary()
        let (_, compilation) = try M07Logical.compile("x", id: "foreign-context", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation)
        let before = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        let failure = try M07Logical.failure { _ = try OpenTypeSemanticProjector().project(doc, profile: .openTypeO2) }
        var ledger = try M07SourceLedger("context-attribution")
        try ledger.record("foreign-source-context", ["sourceCalls": 1, "CoreCalls": 1,
            "compilation": try m02JSON(compilation), "CoreBefore": try m02JSON(before),
            "semanticFailure": try M07Logical.failureRecord(failure, in: doc)]) {
            _ = try M07Logical.exported(before)
            try m02Require(failure.code == .resourceMismatch && failure.nodeID == nil,
                           "Context rejection must not fabricate root/node source attribution")
        }
    }

    @Test func malformedFractionSourceDoesNotBecomeSemanticUnsupported() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        var ledger = try M07SourceLedger("fraction-source-negatives")
        for (index, source) in [#"\frac{x}{y"#, #"\frac{x}"#, #"\dfrac{x}"#, #"\tfrac{x}"#].enumerated() {
            let (request, outcome) = try M07Logical.compile(source, id: "syntax-\(index)", mode: .inline, registry: registry)
            try ledger.record("syntax-\(index)", ["sourceCalls": 1, "CoreCalls": 0,
                "request": try m02JSON(request), "compilation": try m02JSON(outcome), "semantic": "notRun"]) {
                guard case .rejected(let errors) = outcome else {
                    throw M02RuleError(description: "Malformed source must be rejected before any semantic/native attempt")
                }
                try m02Require(errors.contains { $0.backend == .source && $0.code == .invalidSyntax },
                               "Source syntax rejection remains distinct from valid semantic unsupported")
                for error in errors { for span in error.spans { try request.sources.primary.validate(span) } }
            }
        }
    }

    @Test func independentLogicalAuditRefusesLostOriginsDuplicateIDsAndNativeAttributes() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let (_, compilation) = try M07Logical.compile(#"\frac{x}{y}"#, id: "audit-controls", mode: .inline, registry: registry)
        let doc = try M07Logical.document(compilation)
        let original = try M07Logical.exported(CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
            .export(doc, target: .candidate2025))
        let mutations = [
            ("lost-origin", original.markup.replacingOccurrences(of: "data-origin=", with: "data-missing-origin=")),
            ("duplicate-identity", original.markup.replacingOccurrences(of: #"data-node="[0-9]+""#,
                with: "data-node=\"\(doc.draft.root.rawValue)\"", options: .regularExpression)),
            ("native-axis", original.markup.replacingOccurrences(of: "<mfrac", with: "<mfrac data-math-axis=\"5.16\""))
        ]
        var ledger = try M07SourceLedger("logical-audit-controls")
        for (index, mutation) in mutations.enumerated() {
            let changed = CoreExportBundle(notation: original.notation, coreSnapshot: original.coreSnapshot,
                markup: mutation.1, css: original.css, stylesheetRevision: original.stylesheetRevision,
                resourceDependencies: original.resourceDependencies, diagnostics: original.diagnostics)
            let error = try M07Logical.anyFailure { try M07Logical.audit(changed, original: doc) }
            try ledger.record(mutation.0, ["sourceCalls": index == 0 ? 1 : 0,
                "CoreCalls": index == 0 ? 1 : 0, "checkerOnlyMutation": true,
                "changedBundle": try m02JSON(changed), "error": error]) {
                try m02Require(changed.markup != original.markup, "Actual adversarial change, no vacuous refusal")
                try M07Logical.audit(original, original: doc)
            }
        }
    }

    @Test func lineSegmentSourceCompilesButFiniteCoreIsExplicitlyUnsupported() throws {
        // Both spellings lack a stretchyCodePoint entry at the exact pin.
        // U+23AF is not admitted by this finite logical target. This source/Core
        // test neither attempts native layout nor restricts its availability.
        let registry = try RegistrySnapshot.featuresStretchDotless()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        let kinds: [DecorationKind] = [.overlinesegment, .underlinesegment]
        let bases = ["x", "", "a+b+c", #"\frac{x_i}{y^2}"#]
        var ledger = try M07SourceLedger("line-segment-core-unsupported")
        for kind in kinds { for (index, base) in bases.enumerated() { for mode in [MathMode.inline, .display] {
            let id = kind.rawValue + "-\(index)-" + mode.rawValue
            let (request, compilation) = try M07Logical.compile(kind.command + "{" + base + "}",
                id: id, mode: mode, registry: registry)
            let doc = try M07Logical.document(compilation), original = try InspectionEncoding.encode(doc)
            let outcome = try exporter.export(doc, target: .candidate2025)
            try ledger.record(id, ["sourceCalls": 1, "CoreCalls": 1,
                "request": try m02JSON(request), "compilation": try m02JSON(compilation),
                "CoreOutcome": try m02JSON(outcome), "nativeEligibility": "independent; not qualified by this check"]) {
                try m02Require(doc.draft.sources == request.sources
                               && doc.draft.registry.digest.hex == "913ddb25ef9441ee2ff35d200cc9e38e186009f4b8a14ea81664d0c8da7d41cc"
                               && doc.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-stretch.v1"),
                               "Real source accepted under exact new selection and producer")
                let owners = doc.draft.nodes.filter { $0.decorationIntent?.kind == kind }
                try m02Require(owners.count == 1, "One real source line-segment owner, no substituted overline/underline")
                let owner = owners[0]
                try m02Require(owner.origin.recipeID == FeatureContract.decorationRecipeID(kind),
                               "Original authored command/recipe remains in valid notation")
                try doc.draft.sources.validate(owner.origin)
                guard case .unsupported(let errors) = outcome else {
                    throw M02RuleError(description: "Line-segment Core must be unsupported; no unreviewed U+23AF export")
                }
                try m02Require(errors.contains {
                    $0.code == .unsupportedFeature && $0.severity == .error && $0.backend == .core
                        && $0.sourceProfile == doc.draft.sources.primary.profile && $0.spans == owner.origin.spans
                }, "Explicit Core-only unsupported carries the actual original decoration origin")
                try m02Require(original == InspectionEncoding.encode(doc),
                               "Core rejection does not replace or erase compiled source notation")
            }
        } } }
    }

    @Test func nestedLineSegmentCoreRejectionNamesItsOriginalOwner() throws {
        let registry = try RegistrySnapshot.featuresStretchDotless()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        let sources = [#"\hat{\overlinesegment{x}}"#, #"\underlinesegment{\hat{x}}"#,
                       #"\hat{\overlinesegment{x}}+\underlinesegment{y}"#]
        var ledger = try M07SourceLedger("nested-line-segment-attribution")
        for (index, source) in sources.enumerated() { for mode in [MathMode.inline, .display] {
            let id = "nested-line-\(index)-" + mode.rawValue
            let (request, compilation) = try M07Logical.compile(source, id: id, mode: mode, registry: registry)
            let doc = try M07Logical.document(compilation), original = try InspectionEncoding.encode(doc)
            let outcome = try exporter.export(doc, target: .candidate2025)
            try ledger.record(id, ["sourceCalls": 1, "CoreCalls": 1,
                "request": try m02JSON(request), "compilation": try m02JSON(compilation),
                "CoreOutcome": try m02JSON(outcome)]) {
                let owners = doc.draft.nodes.filter { node in
                    guard let kind = node.decorationIntent?.kind else { return false }
                    return kind == .overlinesegment || kind == .underlinesegment
                }
                try m02Require(owners.count == (index == 2 ? 2 : 1), "Actual nested/sibling line-segment source owners")
                guard case .unsupported(let errors) = outcome else {
                    throw M02RuleError(description: "Nested line segment must not acquire a fallback logical carrier")
                }
                try m02Require(errors.contains { error in
                    error.code == .unsupportedFeature && error.backend == .core && error.severity == .error
                        && owners.contains { error.spans == $0.origin.spans }
                }, "Unsupported attribution resolves to a real line-segment owner, not the outer hat/root")
                for owner in owners { try doc.draft.sources.validate(owner.origin) }
                try m02Require(original == InspectionEncoding.encode(doc), "Valid complete nested notation survives Core rejection")
            }
        } }
    }

    @Test func oldFeatureSelectionsKeepTheirLineSegmentSourceExclusions() throws {
        let selections = [try RegistrySnapshot.featuresPrimary(), try RegistrySnapshot.featuresPrimaryDotless(),
                          try RegistrySnapshot.featuresStretch()]
        var ledger = try M07SourceLedger("line-segment-old-source-selections")
        for registry in selections { for kind in [DecorationKind.overlinesegment, .underlinesegment] {
            for mode in [MathMode.inline, .display] {
                let id = registry.identity.revision + "-" + kind.rawValue + "-" + mode.rawValue
                let (request, compilation) = try M07Logical.compile(kind.command + "{x}",
                    id: id, mode: mode, registry: registry)
                try ledger.record(id, ["sourceCalls": 1, "CoreCalls": 0, "semantic": "notRun",
                    "request": try m02JSON(request), "compilation": try m02JSON(compilation)]) {
                    guard case .rejected(let errors) = compilation else {
                        throw M02RuleError(description: "New line-segment source acceptance cannot broaden old selections")
                    }
                    try m02Require(errors.contains { $0.code == .unsupportedFeature && $0.backend == .source },
                                   "Old source unsupported remains separate from new-context Core unsupported")
                    for error in errors { for span in error.spans { try request.sources.primary.validate(span) } }
                }
            }
        } }
    }

    // M08: the new enum must select its paired implementation/source policy;
    // it cannot merely relabel a bundle produced by the frozen old exporter.
    @Test func convergenceTargetRejectsOldPrimarySourceWithoutRelabellingItsCore() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        var ledger = try M07SourceLedger("M08-w19-target-source-pairing")
        for mode in [MathMode.inline, .display] {
            let id = "M08-old-primary-target-pairing-" + mode.rawValue
            let (request, compilation) = try M07Logical.compile("a", id: id, mode: mode, registry: registry)
            let doc = try M07Logical.document(compilation)
            let original = try InspectionEncoding.encode(doc)
            let oldBefore = try exporter.export(doc, target: .candidate2025)
            let selectedNew = try exporter.export(doc, target: .convergenceW19)
            let oldAfter = try exporter.export(doc, target: .candidate2025)
            try ledger.record(id, ["sourceCalls": 1, "CoreCalls": 3,
                "request": try m02JSON(request), "compilation": try m02JSON(compilation),
                "oldBefore": try m02JSON(oldBefore), "selectedConvergence": try m02JSON(selectedNew),
                "oldAfter": try m02JSON(oldAfter), "CoreAfterNative": "notRun"]) {
                try m02Require(doc.draft.registry.digest.hex == "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2",
                               "Actual old source remains outside e727/new81b9 convergence selection")
                let before = try M07Logical.exported(oldBefore)
                try M07Logical.audit(before, original: doc)
                try m02Require(before.stylesheetRevision == "W16.B.Core.features.v1",
                               "Frozen old target retains its original producer")
                guard case .unsupported(let errors) = selectedNew else {
                    throw M02RuleError(description: "New convergence target cannot stamp the old primary Core output")
                }
                try m02Require(!errors.isEmpty && errors.allSatisfy {
                    $0.backend == .core && $0.severity == .error
                        && $0.sourceProfile == doc.draft.sources.primary.profile
                        && ($0.code == .resourceMismatch || $0.code == .unsupportedFeature)
                }, "Context-level target/source mismatch is explicit Core unsupported")
                try m02Require(oldBefore == oldAfter && original == InspectionEncoding.encode(doc),
                               "Rejected new target leaves complete old Core and original document unchanged")
            }
        }
    }
}
