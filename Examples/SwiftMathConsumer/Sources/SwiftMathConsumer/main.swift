import SwiftMathEngine

let engine = MathEngine()
let compiled = try engine.compile(#"\def\f#1{\frac{#1}{2}}\f{x}"#)
let output = try engine.presentationMathML(compiled)
guard output.markup.contains("<mfrac") else { fatalError("Missing fraction") }
print(output.markup)
