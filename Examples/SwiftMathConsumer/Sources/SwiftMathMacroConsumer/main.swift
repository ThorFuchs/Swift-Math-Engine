import SwiftMathEngine

var options = MathCompileOptions()
options.macroSet = MathMacroSet([
    MathMacroDefinition(source: #"\def\square#1{#1^2}"#, documentID: "consumer.square", revision: 1),
    MathMacroDefinition(source: #"\def\half#1{\frac{\square{#1}}{2}}"#, documentID: "consumer.half", revision: 1)
])
let engine = MathEngine()
let source = #"\sqrt{\half{x}}"#
let compiled = try engine.compile(source, options: options)
let output = try engine.presentationMathML(compiled)
guard output.markup.contains("<mfrac"), output.markup.contains("<msqrt"),
      output.markup.contains(source), !output.markup.contains(#"\def\square"#) else {
    fatalError("Consumer macro result or source annotation differs")
}
let core = try engine.mathMLCore(compiled)
guard core.markup.contains("<mfrac"), core.markup.contains("<msqrt"),
      core.markup.contains(source), core.stylesheet.isEmpty else {
    fatalError("Consumer Core output differs")
}
#if os(macOS) || os(Linux)
for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
    var layout = MathLayoutOptions()
    layout.profile = profile
    let outputs = try engine.withLayout(compiled, options: layout,
                                        outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
    let svg = String(decoding: outputs[0].data, as: UTF8.self)
    guard outputs.map(\.mediaType) == ["image/svg+xml", "image/png", "application/pdf"],
          svg.contains("<svg"), svg.contains("<path"), !svg.contains("<text"),
          outputs[1].data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]),
          outputs[2].data.starts(with: Array("%PDF".utf8)),
          outputs[0].width == outputs[1].width, outputs[0].height == outputs[2].height,
          outputs[0].fonts == outputs[1].fonts, outputs[0].fonts == outputs[2].fonts else {
        fatalError("Consumer physical outputs differ")
    }
}
#endif
print("Caller macro, MathML and physical-output consumer passed")
