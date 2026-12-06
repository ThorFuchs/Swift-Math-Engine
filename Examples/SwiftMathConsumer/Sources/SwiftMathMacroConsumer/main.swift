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
#if os(macOS)
let svg = try engine.svg(compiled)
guard svg.contains("<svg"), svg.contains("<path"), !svg.contains("<text") else {
    fatalError("Consumer SVG output differs")
}
#endif
print("Caller macro, Core and available SVG consumer passed")
