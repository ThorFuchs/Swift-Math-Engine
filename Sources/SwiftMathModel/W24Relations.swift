import Foundation

package enum NegatedRelationKind: String, Codable, Hashable, Sendable {
    case notEqual, notElementOf
    package var logicalText: String { self == .notEqual ? "≠" : "∉" }
}

/// Canonical pinned builtin metadata, not author macro execution. Helper documents
/// are independent definition provenance; the char function source is never run.
package struct RelationBuiltinDefinition: Codable, Hashable, Sendable {
    package let macroName, path, blobSHA: String
    package let line: Int
    package let kind: NegatedRelationKind
    package let replacement: SourceDocument
    package let definitionSources: [SourceDocument]
    package let expansionHops: [String]
    package let expansionSteps: Int
    package var logicalText: String { kind.logicalText }
    package var recipeID: String { "W24.relation." + kind.rawValue }
    package var definitionSpan: SourceSpan { .init(source:replacement.key,start:0,end:replacement.text.utf8.count) }
    package static let names = ["\\neq","\\ne","≠","\\notin","∉"]
    private struct Row { let kind:NegatedRelationKind; let line:Int; let hops:[String] }
    private static let rows: [String:Row] = [
        "\\neq": Row(kind:.notEqual,line:296,hops:["\\neq","\\not","\\char","\\char"]),
        "\\ne": Row(kind:.notEqual,line:297,hops:["\\ne","\\neq","\\not","\\char","\\char"]),
        "≠": Row(kind:.notEqual,line:298,hops:["≠","\\neq","\\not","\\char","\\char"]),
        "\\notin": Row(kind:.notElementOf,line:299,hops:["\\notin","\\char"]),
        "∉": Row(kind:.notElementOf,line:301,hops:["∉","\\notin","\\char"]),
    ]
    private static let bodies: [String:String] = [
        "\\neq": "\\html@mathml{\\mathrel{\\not=}}{\\mathrel{\\char`≠}}",
        "\\ne": "\\neq",
        "≠": "\\neq",
        "\\notin": "\\html@mathml{\\mathrel{{\\in}\\mathllap{/\\mskip1mu}}}{\\mathrel{\\char`∉}}",
        "∉": "\\notin",
        "\\not": "\\html@mathml{\\mathrel{\\mathrlap\\@not}\\nobreak}{\\char\"338}",
        "\\,": "\\tmspace+{3mu}{.1667em}",
        "\\thinspace": "\\,",
        "\\tmspace": "\\TextOrMath{\\kern#1#3}{\\mskip#1#2}\\relax",
        "\\char": "defineMacro(\"\\\\char\", function(context) {\n    let token = context.popToken();\n    let base;\n    let number = 0;\n    if (token.text === \"'\") {\n        base = 8;\n        token = context.popToken();\n    } else if (token.text === '\"') {\n        base = 16;\n        token = context.popToken();\n    } else if (token.text === \"`\") {\n        token = context.popToken();\n        if (token.text[0] === \"\\\\\") {\n            number = token.text.charCodeAt(1);\n        } else if (token.text === \"EOF\") {\n            throw new ParseError(\"\\\\char` missing argument\");\n        } else {\n            number = token.text.charCodeAt(0);\n        }\n    } else {\n        base = 10;\n    }\n    if (base) {\n        // Parse a number in the given base, starting with first `token`.\n        number = digitToNumber[token.text];\n        if (number == null || number >= base) {\n            throw new ParseError(`Invalid base-${base} digit ${token.text}`);\n        }\n        let digit;\n        while ((digit = digitToNumber[context.future().text]) != null &&\n               digit < base) {\n            number *= base;\n            number += digit;\n            context.popToken();\n        }\n    }\n    return `\\\\@char{${number}}`;\n});\n\n// \\newcommand{\\macro}[args]{definition}\n// \\renewcommand{\\macro}[args]{definition}\n",
    ]
    private static func source(_ name:String) throws -> SourceDocument {
        guard let text = bodies[name] else { throw ContractError.invalid("Missing canonical relation helper") }
        return .init(key:.init(documentID:"katex:"+W23Contract.katexCommit+":src/macros.ts:"+name,revision:1),
            text:text,profile:W23Contract.sourceProfile)
    }
    package init(macroName:String) throws {
        guard Self.names.contains(where:{$0.utf8.elementsEqual(macroName.utf8)}),let row = Self.rows[macroName] else {
            throw ContractError.invalid("Unknown finite relation builtin")
        }
        self.macroName = macroName; path = "src/macros.ts"
        blobSHA = "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f"; line = row.line; kind = row.kind
        replacement = try Self.source(macroName); expansionHops = row.hops; expansionSteps = row.hops.count
        var seen = Set<String>(); var values:[SourceDocument] = []
        for name in row.hops where seen.insert(name).inserted { values.append(try Self.source(name)) }
        definitionSources = values
    }
    package func validate() throws {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        guard try e.encode(self) == e.encode(Self(macroName:macroName)) else { throw ContractError.invalid("Changed finite relation definition/hops/charge") }
    }
    private enum CodingKeys:CodingKey { case macroName,path,blobSHA,line,kind,replacement,definitionSources,expansionHops,expansionSteps }
    package init(from decoder:any Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        macroName = try c.decode(String.self,forKey:.macroName); path = try c.decode(String.self,forKey:.path)
        blobSHA = try c.decode(String.self,forKey:.blobSHA); line = try c.decode(Int.self,forKey:.line)
        kind = try c.decode(NegatedRelationKind.self,forKey:.kind); replacement = try c.decode(SourceDocument.self,forKey:.replacement)
        definitionSources = try c.decode([SourceDocument].self,forKey:.definitionSources)
        expansionHops = try c.decode([String].self,forKey:.expansionHops); expansionSteps = try c.decode(Int.self,forKey:.expansionSteps)
        try validate()
    }
}

package struct NegatedRelationIntent: Codable, Hashable, Sendable {
    package let revision, builtinName: String
    package let kind: NegatedRelationKind
    package init(builtinName:String) throws {
        revision = "W24.RelationIntent.v1"; self.builtinName = builtinName
        kind = try RelationBuiltinDefinition(macroName:builtinName).kind
    }
    package func validate() throws {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        guard try e.encode(self) == e.encode(Self(builtinName:builtinName)) else { throw ContractError.invalid("Changed finite relation intent") }
    }
    private enum CodingKeys:CodingKey { case revision,builtinName,kind }
    package init(from decoder:any Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self); revision = try c.decode(String.self,forKey:.revision)
        builtinName = try c.decode(String.self,forKey:.builtinName); kind = try c.decode(NegatedRelationKind.self,forKey:.kind)
        try validate()
    }
}

extension W24Contract {
    static func validateRelation(_ node:NotationNode,in draft:NotationDraft,authenticatedMacro:Bool) throws {
        let origins = node.origin.expansions.filter{$0.relationDefinition != nil}
        guard let intent = node.negatedRelationIntent else {
            guard origins.isEmpty else { throw ContractError.invalid("Unowned relation definition metadata") }; return
        }
        try intent.validate()
        let def = try RelationBuiltinDefinition(macroName:intent.builtinName)
        guard draft.registry == (try sourceRegistry),draft.sources.primary.profile == sourceProfile,
              (draft.producer == .compatibilityCompiler(revision:compilerProducer) ||
               (authenticatedMacro && (draft.producer == .compatibilityCompiler(revision:MacroCompilationContract.sharedV14CompilerProducer) ||
                                       draft.producer == .compatibilityCompiler(revision:MacroCompilationContract.sharedV15CompilerProducer)))),
              draft.atomContractRevision == FeatureContract.revision,
              case .atom(let text,let role,let atomClass,let variant) = node.kind,
              text.utf8.elementsEqual(def.logicalText.utf8),role == .symbol,atomClass == .relation,variant == .normal,
              origins.count == 1,node.origin.expansions.count == 1,
              (origins[0].generatedRelation.map { $0.contributors == node.origin.spans } ?? (node.origin.spans == [origins[0].invocation])),
              origins[0].relationDefinition == def,node.origin.recipeID == def.recipeID,
              node.compatibilityFace == nil,node.coreText == nil,node.fontRecipe == nil,
              node.operatorIntent == nil,node.delimiterIntent == nil,node.fenceIntent == nil,
              node.operatorNameAtom == nil,node.glueIntent == nil,node.spaceIntent == nil,
              node.decorationIntent == nil,node.generalizedFractionIntent == nil,node.rawDataAnnotation == nil else {
            throw ContractError.invalid("Relation intent is outside exact W24 logical/source tuple")
        }
    }
}
