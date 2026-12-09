import SwiftMathModel

/// New-profile logical TeX spacing, in mu of the local STIX size. The exact
/// eight-class/tight table comes from pinned0.19.1 Source/src/spacingData.ts;
/// no KaTeX physical face, width, italic metric or DOM geometry is consumed.
enum OpenTypeCommonSpacing {
    static func cancelled(_ input: [AtomClass]) -> [AtomClass] {
        var classes = input
        for i in classes.indices where classes[i] == .binary {
            if i == 0 || [.binary,.open,.relation,.operator,.punctuation].contains(classes[i-1]) {
                classes[i] = .ordinary
            }
        }
        for i in classes.indices where classes[i] == .binary {
            if i == classes.count-1 || [.relation,.close,.punctuation].contains(classes[i+1]) {
                classes[i] = .ordinary
            }
        }
        return classes
    }

    static func mu(_ left: AtomClass, _ right: AtomClass, tight: Bool) -> Int {
        if tight {
            switch (left,right) {
            case (.ordinary,.operator), (.operator,.ordinary), (.operator,.operator),
                 (.close,.operator), (.inner,.operator): return 3
            default: return 0
            }
        }
        switch (left,right) {
        case (.ordinary,.operator), (.ordinary,.inner),
             (.operator,.ordinary), (.operator,.operator), (.operator,.inner),
             (.close,.operator), (.close,.inner),
             (.punctuation,.ordinary), (.punctuation,.operator), (.punctuation,.open),
             (.punctuation,.close), (.punctuation,.punctuation), (.punctuation,.inner),
             (.inner,.ordinary), (.inner,.operator), (.inner,.open), (.inner,.punctuation), (.inner,.inner): return 3
        case (.ordinary,.binary), (.binary,.ordinary), (.binary,.operator), (.binary,.open), (.binary,.inner),
             (.close,.binary), (.inner,.binary): return 4
        case (.ordinary,.relation), (.operator,.relation), (.relation,.ordinary), (.relation,.operator),
             (.relation,.open), (.relation,.inner), (.close,.relation), (.punctuation,.relation), (.inner,.relation): return 5
        default: return 0
        }
    }
}
