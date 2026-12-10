// Runs the portable native layout on any platform, with font metrics built
// from CoreText observations that the macOS gate dumps
// (`native.py --dump-measurements`). It follows HeadlessEngine's latest
// profile route by route up to layout; drawing is not reproduced, and
// neither are the mixed-text routes.
//
// Usage: LayoutProbe <measurements.json> <katex|opentype|ibmplex> <inline|display> <source>
//        LayoutProbe <measurements.json> --batch <inputs.jsonl> <results.jsonl>
//   inputs.jsonl rows: {"source": …, "mode": …}; results add backend, ok, route, stage, message.
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathDigest
import SwiftMathTeX
import SwiftMathEngine
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathLayout
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources

struct Observation: Decodable { let s: UInt32?; let g: UInt16; let a: Double; let i: [Double]? }
struct Dump: Decodable {
    let katex: [String: [Observation]]; let opentype: [String: [Observation]]
    /// IBM Plex Math ink, from Tools/Coverage/plex_measurements.py (fontTools bounds).
    let ibmplex: [String: [Observation]]?
}
struct Inventory: Decodable {
    let files: [Entry]
    struct Entry: Decodable { let path: String; let bytes: Int; let sha256: String }
}
struct Failure: Error { let stage: String; let message: String }

func failure(_ stage: String, _ diagnostics: [Diagnostic], _ message: String) -> Failure {
    Failure(stage: stage, message: ([message] + diagnostics.map(\.message)).joined(separator: " | "))
}
func require(_ outcome: NativeOutcome) throws -> LayoutResult {
    switch outcome {
    case .laidOut(let value): return value
    case .unavailable(let d), .unsupported(let d), .rejected(let d), .failed(let d): throw failure("layout", d, "Layout did not complete")
    case .notImplemented: throw Failure(stage: "layout", message: "Layout is not implemented for this input")
    }
}

/// KaTeX-font metrics as KaTeXFontProvider prepares them, from observations.
final class KaTeXFonts {
    let closure: FontClosure, metrics: PreparedKaTeXMetrics
    let observations: [KaTeXFace: [UInt32: Observation]]
    init(_ dump: Dump, _ s: W24OwnerSelections) throws {
        let context = KaTeXPreparationContext.w24EverydaySource
        let op = s.operatorDelimiter, selection = op.fontStyle
        let inventoryData = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        let inventory = try JSONDecoder().decode(Inventory.self, from: inventoryData)
        var observed: [KaTeXFace: [UInt32: Observation]] = [:]
        for face in KaTeXFace.allCases {
            observed[face] = Dictionary((dump.katex[face.rawValue] ?? []).compactMap { o in o.s.map { ($0, o) } }, uniquingKeysWith: { a, _ in a })
        }
        observations = observed
        var resources: [FontResource] = [], prepared: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]] = [:]
        for face in KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: op) {
            guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
                  let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else { throw Failure(stage: "resources", message: "missing face") }
            let sfnt = try SFNTIdentity(bytes: Array(try Data(contentsOf: url)))
            resources.append(try FontResource(id: face.fontID, binarySHA256: SHA256Digest(entry.sha256), faceIndex: 0,
                postScriptName: "KaTeX_" + face.rawValue, glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: sfnt.unitsPerEm))
            var glyphs: [UInt32: PreparedKaTeXGlyph] = [:]
            for scalar in KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: op) {
                let expected = context.usesFontStyleContract ? KaTeXMetrics.physicalAdvance(scalar, face: face) : KaTeXMetrics.character(scalar, face: face)?.advance
                guard let expected, let o = observed[face]?[scalar], o.g != 0 else { throw Failure(stage: "resources", message: "Unprepared scalar \(face.rawValue)/\(scalar)") }
                guard abs(o.a / 1000 - expected) <= 0.000001 else { throw Failure(stage: "resources", message: "advance mismatch \(face.rawValue)/\(scalar)") }
                let ink = o.i ?? [0, 0, 0, 0]
                glyphs[scalar] = try .init(glyph: .init(rawValue: o.g), inkX: ink[0] / 1000, inkY: ink[1] / 1000, inkWidth: ink[2] / 1000, inkHeight: ink[3] / 1000)
            }
            prepared[face] = glyphs
        }
        closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
            inventorySHA256: SHA256Digest("58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc")), fonts: resources, stage: .observed)
        metrics = try PreparedKaTeXMetrics(closure: closure, glyphs: prepared, context: context, selection: selection, operatorSelection: op,
            tableSelection: s.table, authoringSelection: s.authoring, featureSelection: s.feature)
    }

    /// As KaTeXFontProvider.prepareStyledTextSpaces.
    func sharedSpaces(_ selection: MacroSelection) throws -> PreparedStyledTextSpaces {
        let v12 = [MacroSelection.sharedV12, .sharedV13, .sharedV14, .sharedV15, .latest].contains(selection)
        let v11 = v12 || selection == .sharedV11
        let v9 = v11 || selection == .sharedV9 || selection == .sharedV10
        let v8 = selection == .sharedV8
        let candidates: [KaTeXFace] = [.main, .mainBold, .mainItalic, .mainBoldItalic, .sansSerif, .sansSerifBold, .sansSerifItalic, .typewriter]
        var spaces: [FontID: PreparedTextSpace] = [:], all: [FontID: [UInt32: PreparedStyledTextGlyph]] = [:]
        for face in candidates where closure.fonts.contains(where: { $0.id == face.fontID }) {
            guard let nbsp = observations[face]?[0xa0] else { throw Failure(stage: "resources", message: "no NBSP") }
            spaces[face.fontID] = try PreparedTextSpace(resources: closure, font: face.fontID, glyph: .init(rawValue: nbsp.g), advanceEm: nbsp.a / 1000)
            let scalars = Array(UInt32(33)...UInt32(126)) + [UInt32(0x00a3)]
                + (v9 ? SharedTextUnicodeV9.accentScalars.sorted() : v8 ? SharedTextUnicodeV8.accentScalars.sorted() : [])
                + (v11 ? SharedTextUnicodeV11.dotlessScalars.sorted() : []) + (v12 ? SharedTextUnicodeV12.addedAccentScalars.sorted() : [])
            var records: [UInt32: PreparedStyledTextGlyph] = [:]
            for scalar in scalars {
                let physicalAdvance = v11 && face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
                let metricScalar: UInt32 = physicalAdvance == nil ? scalar : 77
                guard let raw = KaTeXMetrics.character(metricScalar, face: face), let o = observations[face]?[scalar], o.g != 0, let ink = o.i else { continue }
                let advance = o.a / 1000
                guard abs((physicalAdvance ?? raw.advance) - advance) <= (physicalAdvance == nil ? 0.0011 : 0.000001) else { continue }
                records[scalar] = try .init(font: face.fontID, scalar: scalar, glyph: .init(rawValue: o.g), advanceEm: advance,
                    inkX: ink[0] / 1000, inkY: ink[1] / 1000, inkWidth: ink[2] / 1000, inkHeight: ink[3] / 1000,
                    sharedV8Accent: v8, sharedV9Accent: v9, sharedV11Dotless: v11, sharedV12Accents: v12, compatibilityMetricScalar: metricScalar)
            }
            all[face.fontID] = records
        }
        return try .init(resources: closure, spaces: spaces, glyphs: all, unicodeSelection: true, sharedV8Accents: v8,
                         sharedV9Accents: v9, sharedV11Dotless: v11, sharedV12Accents: v12)
    }
}

/// OpenType metrics as OpenTypeFontProvider prepares them, from observations.
func openTypeOwner(_ dump: Dump, profile: LayoutProfile, face: OpenTypeMathFace) throws -> (PreparedOpenTypeMetrics, OpenTypeRequestGate, FontClosure) {
    let structural = profile != .openTypeW24 && !profile.rawValue.contains("macro.symbols") && ![LayoutProfile.openTypeMacroSymbolsV1, .openTypeMacroScriptsV1, .openTypeMacroStructuresV1, .openTypeMacroStructuresV2, .openTypeMacroDefinitionsV1, .openTypeMacroDefinitionsV2, .openTypeMacroBuiltinsV1].contains(profile)
    let identity: OpenTypeMathResourceIdentity = try structural ? .w26Dotless(face) : .w24(face)
    let bytes = try OpenTypeMathResources.mathData(face, structural ? .dotless : .w24)
    let data = try OpenTypeFontData(bytes: Array(bytes), resource: identity.font, mathSHA256: identity.mathSHA256)
    let observed = face == .stixTwo ? dump.opentype["math"] : dump.ibmplex?["math"]
    guard let observed else { throw Failure(stage: "resources", message: "no measurements for \(face)") }
    let ink = Dictionary(observed.map { ($0.g, $0) }, uniquingKeysWith: { a, _ in a })
    func measure(_ glyph: GlyphID) throws -> OpenTypeGlyphMeasurement {
        guard let o = ink[glyph.rawValue], let r = o.i else { throw Failure(stage: "resources", message: "no observation for glyph \(glyph.rawValue)") }
        return try .init(glyph: glyph, advance: data.advance(of: glyph), inkX: FontDesignUnits(r[0]), inkY: FontDesignUnits(r[1]),
                         inkWidth: FontDesignUnits(r[2]), inkHeight: FontDesignUnits(r[3]))
    }
    var accentRoles: OpenTypeAccentRoleInventory?, decorationRoles: OpenTypeDecorationRoleInventory?
    let physicalGlyphs: [GlyphID], scalars: [OpenTypeW23FontInventory.Scalar]
    if structural {
        let inventory = try OpenTypeW25FontInventory(data: data, profile: .openTypeW25V5)
        accentRoles = try .init(data: data, gsubTable: OpenTypeSFNT(bytes: Array(bytes)).table("GSUB"), rolesData: OpenTypeMathResources.accentRolesData(face))
        decorationRoles = try .init(data: data, rolesData: OpenTypeMathResources.decorationRolesData(face))
        physicalGlyphs = Set(inventory.physicalGlyphs + accentRoles!.physicalGlyphs + decorationRoles!.physicalGlyphs).sorted { $0.rawValue < $1.rawValue }
        scalars = inventory.scalars
    } else {
        let inventory = try OpenTypeW24FontInventory(data: data)
        physicalGlyphs = inventory.physicalGlyphs; scalars = inventory.scalars
    }
    var physical: [GlyphID: OpenTypeGlyphMeasurement] = [:], glyphs: [UInt32: OpenTypeGlyphMeasurement] = [:]
    for glyph in physicalGlyphs { physical[glyph] = try measure(glyph) }
    for record in scalars { if let id = record.glyph { glyphs[record.logicalScalar] = physical[id] } }
    let closure = try FontClosure(resolution: .openTypeMath(identity), fonts: [identity.font], stage: .observed)
    let owner = UUID()
    let metrics = try PreparedOpenTypeMetrics(identity: identity, closure: closure, data: data, ownerIdentity: owner, glyphs: glyphs,
        profile: profile, physicalGlyphs: physical, accentRoles: accentRoles, decorationRoles: decorationRoles)
    let gate = try OpenTypeRequestGate(closure: closure, ownerIdentity: owner, maximumRequests: 1, profile: profile, assertContext: {})
    return (metrics, gate, closure)
}

let latestOrder: [String] = ["math", "mathStructural", "mathBraceLabels", "latest", "sharedV14", "sharedV13", "sharedV12", "sharedV11", "sharedV10", "sharedV9", "sharedV8",
    "sharedV7", "sharedV6", "sharedV5", "sharedV4", "sharedV3", "sharedV2", "sharedV1", "builtinsV1", "definitionsV2", "definitionsV1", "structuresV2"]
let macroSelections: [String: MacroSelection] = ["latest": .latest, "sharedV15": .sharedV15, "sharedV14": .sharedV14, "sharedV13": .sharedV13, "sharedV12": .sharedV12,
    "sharedV11": .sharedV11, "sharedV10": .sharedV10, "sharedV9": .sharedV9, "sharedV8": .sharedV8, "sharedV7": .sharedV7, "sharedV6": .sharedV6,
    "sharedV5": .sharedV5, "sharedV4": .sharedV4, "sharedV3": .sharedV3, "sharedV2": .sharedV2, "sharedV1": .sharedV1, "builtinsV1": .builtinsV1,
    "definitionsV2": .definitionsV2, "definitionsV1": .definitionsV1, "structuresV2": .structuresV2]

struct Engine {
    let dump: Dump, registry: RegistrySnapshot, compiler: TeXCompiler, katex: KaTeXFonts
    init(_ path: String) throws {
        dump = try JSONDecoder().decode(Dump.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        registry = try RegistrySnapshot.w24EverydaySourceShared()
        compiler = TeXCompiler(registry: registry)
        katex = try KaTeXFonts(dump, RegistrySnapshot.w24EverydayOwnerSelectionsShared())
    }

    func route(_ name: String, _ source: String, _ mode: String, face: OpenTypeMathFace?) throws -> LayoutResult {
        let document = SourceDocument(key: .init(documentID: "probe", revision: 0), text: source, profile: .katex0191)
        let request: CompileRequest
        do { request = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: mode == "display" ? .display : .inline, budgets: .init()) }
        catch { throw Failure(stage: "source", message: "\(error)") }
        let size = try DrawingPoints(20)
        if name.hasPrefix("math") {
            let availability: CompilationAvailability
            do { availability = try MathEngine(compiler: compiler).compile(request) } catch { throw Failure(stage: "source", message: "\(error)") }
            guard case .completed(.compiled(let notation)) = availability else { throw Failure(stage: "source", message: "rejected") }
            if ProcessInfo.processInfo.environment["PROBE_NODES"] != nil { Swift.dump(notation, maxDepth: 12) }
            if let face {
                // As HeadlessEngine.mathOpenType for each HeadlessOpenTypeMathSelection.
                let selected: LayoutProfile = name == "mathBraceLabels" ? .openTypeRC1BraceLabelsV1 : name == "mathStructural" ? .openTypeW25V5 : .openTypeW24
                let (metrics, gate, closure) = try openTypeOwner(dump, profile: selected, face: face)
                let projection: OpenTypeSemanticProjection
                do { projection = try OpenTypeSemanticProjector().project(notation, profile: selected) } catch { throw Failure(stage: "projection", message: "\(error)") }
                let layoutRequest = try LayoutRequest(notation: notation, profile: selected, nominalSize: size, resources: closure)
                try gate.begin(token: .init(id: "probe", generation: 0), request: layoutRequest)
                defer { try? gate.end() }
                do { return try require(OpenTypeLayout(metrics: metrics, projection: projection, requestGate: gate).layoutWithSelections(layoutRequest).outcome) }
                catch let f as Failure { throw f } catch { throw Failure(stage: "layout", message: "\(error)") }
            } else {
                let layoutRequest = try LayoutRequest(notation: notation, profile: .rhoeTeXW24, nominalSize: size, resources: katex.closure)
                do { return try require(KaTeXLayout(metrics: katex.metrics).layout(layoutRequest)) }
                catch let f as Failure { throw f } catch { throw Failure(stage: "layout", message: "\(error)") }
            }
        }
        guard let selection = macroSelections[name] else { throw Failure(stage: "request", message: "unknown route") }
        let compilation: AuthenticatedMacroCompilation
        do {
            switch try compiler.compileMacro(MacroCompileRequest(compile: request, selection: selection)) {
            case .compiled(let value): compilation = value
            case .rejected: throw Failure(stage: "source", message: "rejected")
            }
        } catch let f as Failure { throw f } catch { throw Failure(stage: "source", message: "\(error)") }
        let shared = name.hasPrefix("shared")
        if let face {
            if shared && selection != .sharedV2 && compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil }) {
                throw Failure(stage: "skipped", message: "shared OpenType text route is not reproduced")
            }
            if selection == .sharedV2, compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil }) {
                throw Failure(stage: "projection", message: "Shared v2 mixed-text OpenType is not yet connected")
            }
            let projection: OpenTypeSemanticProjection
            do { projection = try OpenTypeSemanticProjector().projectMacro(compilation) } catch { throw Failure(stage: "projection", message: "\(error)") }
            let profile = selection.openTypeProfile
            let (metrics, gate, closure) = try openTypeOwner(dump, profile: profile, face: face)
            let layoutRequest = try LayoutRequest(notation: compilation.notation, profile: profile, nominalSize: size, resources: closure)
            try gate.begin(token: .init(id: "probe", generation: 0), request: layoutRequest)
            defer { try? gate.end() }
            do { return try require(OpenTypeLayout(metrics: metrics, projection: projection, requestGate: gate).layout(layoutRequest)) }
            catch let f as Failure { throw f } catch { throw Failure(stage: "layout", message: "\(error)") }
        } else {
            do {
                if shared { return try require(KaTeXLayout(metrics: katex.metrics).layoutSharedMacro(compilation, spaces: katex.sharedSpaces(selection), nominalSize: size)) }
                return try require(KaTeXLayout(metrics: katex.metrics).layoutMacro(compilation, nominalSize: size, resources: katex.closure))
            } catch let f as Failure { throw f } catch { throw Failure(stage: "layout", message: "\(error)") }
        }
    }

    /// As HeadlessEngine.renderLatest: the first route that lays out wins; a
    /// later-stage failure is reported in preference to source rejections.
    func latest(_ source: String, _ mode: String, face: OpenTypeMathFace?) -> (ok: Bool, route: String?, stage: String, message: String, trace: [String], digest: String?) {
        var later: (String, Failure)?, trace: [String] = []
        for name in latestOrder where face != nil || !name.hasPrefix("math") || name == "math" {
            do {
                let result = try route(name, source, mode, face: face)
                return (true, name, "", "", trace, Digest.hex(Digest.sha256(Data(result.displayList.drawingFingerprint.utf8))))
            }
            catch let f as Failure {
                trace.append("\(name): [\(f.stage)] \(f.message)")
                if f.stage != "source" && later == nil { later = (name, f) }
            } catch { trace.append("\(name): \(error)") }
        }
        if let later { return (false, later.0, later.1.stage, later.1.message, trace, nil) }
        return (false, nil, "source", "Source compilation failed", trace, nil)
    }
}

let args = CommandLine.arguments
if args.count == 5, args[2] != "--batch" {
    let engine = try Engine(args[1])
    let r = engine.latest(args[4], args[3], face: args[2] == "opentype" ? .stixTwo : args[2] == "ibmplex" ? .ibmPlex : nil)
    for line in r.trace { print("  " + line) }
    print(r.ok ? "OK via \(r.route!)" : "FAILED [\(r.stage)] via \(r.route ?? "-"): \(r.message)")
} else if args.count == 5 {
    let engine = try Engine(args[1])
    struct Input: Decodable { let source: String; let mode: String }
    struct Row: Encodable { let source, mode, backend: String; let ok: Bool; let route: String?; let stage, message: String; let digest: String? }
    let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var out = Data()
    for line in try String(contentsOfFile: args[3], encoding: .utf8).split(separator: "\n") {
        let input = try JSONDecoder().decode(Input.self, from: Data(line.utf8))
        let backends: [(String, OpenTypeMathFace?)] = [("kaTeXFonts", nil), ("openType", .stixTwo)] + (engine.dump.ibmplex == nil ? [] : [("ibmPlex", .ibmPlex)])
        for (backend, face) in backends {
            let r = engine.latest(input.source, input.mode, face: face)
            out += try encoder.encode(Row(source: input.source, mode: input.mode, backend: backend, ok: r.ok, route: r.route, stage: r.stage, message: r.message, digest: r.digest))
            out += Data("\n".utf8)
        }
    }
    try out.write(to: URL(fileURLWithPath: args[4]))
} else {
    FileHandle.standardError.write(Data("usage: LayoutProbe <measurements.json> <katex|opentype|ibmplex> <inline|display> <source>\n       LayoutProbe <measurements.json> --batch <inputs.jsonl> <results.jsonl>\n".utf8))
    exit(2)
}
