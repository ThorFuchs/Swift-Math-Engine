import Foundation

/// Exact binary resources only. C verifies bytes/native identity and owns preparation.
/// This is not a font resolver, semantic catalogue, metrics engine or Lab dependency.
package enum KaTeXFontAssets {
    package static let revision = "W01.katex-fonts.v1"
    package static let commit = "6ea2dc97188f0cc282e05a9690418ae7fe5457ba"
    package static var rootURL: URL {
        // Apple bundles keep the copied folder below resourceURL; Linux bundles flatten it.
        let base = Bundle.module.resourceURL ?? Bundle.module.bundleURL
        let nested = base.appendingPathComponent("Resources", isDirectory: true)
        return FileManager.default.fileExists(atPath: nested.appendingPathComponent("font-inventory.json").path) ? nested : base
    }
    package static var inventoryURL: URL { rootURL.appendingPathComponent("font-inventory.json") }
    package static func fontURL(fileName: String) -> URL? {
        // The exact file list comes from the bundled immutable inventory; no fuzzy lookup.
        guard !fileName.isEmpty, fileName == (fileName as NSString).lastPathComponent,
              fileName.hasPrefix("KaTeX_"), fileName.hasSuffix(".ttf") else { return nil }
        let url = rootURL.appendingPathComponent("Fonts", isDirectory: true).appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
