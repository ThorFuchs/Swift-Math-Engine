import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation

private func w23Project(_ document: ValidatedNotationDocument) throws -> OpenTypeSemanticProjection {
    try OpenTypeSemanticProjector().project(document, profile: .openTypeW23)
}











