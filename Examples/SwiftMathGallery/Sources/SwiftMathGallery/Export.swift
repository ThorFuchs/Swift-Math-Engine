import SwiftUI
import UniformTypeIdentifiers
import SwiftMathSwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// The files SwiftMath writes for a formula.
enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf, svg, png, mathML
    var id: Self { self }
    var title: String {
        switch self {
        case .pdf: "PDF"
        case .svg: "SVG"
        case .png: "PNG"
        case .mathML: "MathML"
        }
    }
    var symbol: String {
        switch self {
        case .pdf: "doc.richtext"
        case .svg: "square.on.circle"
        case .png: "photo"
        case .mathML: "chevron.left.forwardslash.chevron.right"
        }
    }
    var type: UTType {
        switch self {
        case .pdf: .pdf
        case .svg: .svg
        case .png: .png
        case .mathML: UTType(filenameExtension: "mml", conformingTo: .xml) ?? .xml
        }
    }
}

struct ExportRequest: Identifiable, Sendable {
    let id = UUID()
    let source: String
    let display: Bool
    let font: GalleryFont
    let pointSize: Double
    let format: ExportFormat
}

enum Export {
    /// The file's bytes: vector PDF and SVG, PNG at three pixels per point,
    /// or Presentation MathML (which needs no font).
    static func data(_ request: ExportRequest) throws -> Data {
        let output: OutputFormat = switch request.format {
        case .pdf: .pdf(request.font.mathFont)
        case .svg: .svg(request.font.mathFont)
        case .png: .png(request.font.mathFont, pixelsPerPoint: 3)
        case .mathML: .presentationMathML()
        }
        return try FormulaRenderer().render(RenderRequest(tex: request.source, mode: request.display ? .display : .inline,
            output: output, pointSize: request.pointSize, padding: 4)).data
    }

    static func mathML(_ source: String, display: Bool) throws -> String {
        let data = try FormulaRenderer().render(RenderRequest(tex: source, mode: display ? .display : .inline,
                                                               output: .presentationMathML())).data
        return String(decoding: data, as: UTF8.self)
    }
}

struct ExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = ExportFormat.allCases.map(\.type)
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct ExportSheet: ViewModifier {
    @Binding var request: ExportRequest?
    @State private var document: ExportDocument?
    @State private var failure: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.id) {
                guard let request else { return }
                do { document = ExportDocument(data: try Export.data(request)) }
                catch { failure = (error as? FormulaFailure)?.message ?? String(describing: error); self.request = nil }
            }
            .fileExporter(isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil; request = nil } }),
                          document: document, contentType: request?.format.type ?? .pdf,
                          defaultFilename: "formula") { _ in document = nil; request = nil }
            .alert("Export failed", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK") { failure = nil }
            } message: { Text(failure ?? "") }
    }
}

extension View {
    func exportSheet(_ request: Binding<ExportRequest?>) -> some View { modifier(ExportSheet(request: request)) }
}

enum Clipboard {
    @MainActor static func copy(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}

/// The export buttons for a formula, one per format. When several fonts are
/// shown, each drawn format asks for its font, so a file is never drawn in a
/// font chosen out of sight.
struct ExportItems: View {
    let fonts: [GalleryFont]
    let title: (ExportFormat) -> String
    let export: (ExportFormat, GalleryFont) -> Void

    var body: some View {
        ForEach(ExportFormat.allCases) { format in
            if format == .mathML || fonts.count < 2 {
                Button(title(format), systemImage: format.symbol) { export(format, fonts.first ?? .kaTeXFonts) }
            } else {
                Menu(title(format), systemImage: format.symbol) {
                    ForEach(fonts) { font in
                        Button(font.title) { export(format, font) }
                    }
                }
            }
        }
    }
}
