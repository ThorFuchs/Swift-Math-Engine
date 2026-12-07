import RhoeMathModel

/// The pinned stretchy.ts recipes: fixed-width end pieces within clipped 400em paths.
enum LabelledArrowGeometry {
    private struct Recipe { let paths: [String]; let minimum, height: Double; let rightAligned: Bool }
    private static func recipe(_ command: StretchArrowCommand) -> Recipe {
        switch command {
        case .right: .init(paths: ["rightarrow"], minimum: 1.469, height: 0.522, rightAligned: true)
        case .left: .init(paths: ["leftarrow"], minimum: 1.469, height: 0.522, rightAligned: false)
        case .doubleRight: .init(paths: ["doublerightarrow"], minimum: 1.526, height: 0.56, rightAligned: true)
        case .doubleLeft: .init(paths: ["doubleleftarrow"], minimum: 1.526, height: 0.56, rightAligned: false)
        case .both: .init(paths: ["leftarrow", "rightarrow"], minimum: 1.75, height: 0.522, rightAligned: false)
        case .doubleBoth: .init(paths: ["doubleleftarrow", "doublerightarrow"], minimum: 1.75, height: 0.56, rightAligned: false)
        case .hookLeft: .init(paths: ["leftarrow", "righthook"], minimum: 1.08, height: 0.522, rightAligned: false)
        case .hookRight: .init(paths: ["lefthook", "rightarrow"], minimum: 1.08, height: 0.522, rightAligned: false)
        case .twoHeadLeft: .init(paths: ["twoheadleftarrow"], minimum: 0.888, height: 0.334, rightAligned: false)
        case .twoHeadRight: .init(paths: ["twoheadrightarrow"], minimum: 0.888, height: 0.334, rightAligned: true)
        case .harpoonLeftUp: .init(paths: ["leftharpoon"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .harpoonRightUp: .init(paths: ["rightharpoon"], minimum: 0.888, height: 0.522, rightAligned: true)
        case .harpoonLeftDown: .init(paths: ["leftharpoondown"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .harpoonRightDown: .init(paths: ["rightharpoondown"], minimum: 0.888, height: 0.522, rightAligned: true)
        case .harpoonsLeftRight: .init(paths: ["leftharpoonplus", "rightharpoondownplus"], minimum: 1.75, height: 0.716, rightAligned: false)
        case .harpoonsRightLeft: .init(paths: ["leftharpoondownplus", "rightharpoonplus"], minimum: 1.75, height: 0.716, rightAligned: false)
        case .toFrom: .init(paths: ["leftToFrom", "rightToFrom"], minimum: 1.75, height: 0.528, rightAligned: false)
        case .mapsto: .init(paths: ["leftmapsto", "rightarrow"], minimum: 1.5, height: 0.522, rightAligned: false)
        case .longEqual: .init(paths: ["longequal"], minimum: 0.888, height: 0.334, rightAligned: false)
        case .rightLeftArrows: .init(paths: ["baraboveleftarrow", "rightarrowabovebar"], minimum: 1.75, height: 0.901, rightAligned: false)
        case .rightEquilibrium: .init(paths: ["baraboveshortleftharpoon", "rightharpoonaboveshortbar"], minimum: 1.75, height: 0.716, rightAligned: false)
        case .leftEquilibrium: .init(paths: ["shortbaraboveleftharpoon", "shortrightharpoonabovebar"], minimum: 1.75, height: 0.716, rightAligned: false)
        }
    }
    static func plan(_ command: StretchArrowCommand, width: Double, axis: Double, em: Double) throws -> CompatibilityStretchGeometry.Plan {
        try FeatureGeometry.finite([width, axis, em, 400 * em])
        guard width >= 0, em > 0 else { throw ContractError.invalid("Invalid labelled arrow geometry") }
        let r = recipe(command), w = max(width, r.minimum * em), h = r.height * em
        guard w <= 400 * em else { throw ContractError.limitExceeded("Stretch body exceeds the finite pinned 400em path envelope") }
        let top = axis + h / 2
        let paths: [FeaturePathDrawing]
        if r.paths.count == 1 {
            paths = [.init(name:r.paths[0],scaleX:em/1000,scaleY:em/1000,x:r.rightAligned ? w-400*em : 0,top:top,
                           clip:.init(minX:0,minY:top-h,maxX:w,maxY:top))]
        } else {
            paths = [.init(name:r.paths[0],scaleX:em/1000,scaleY:em/1000,x:0,top:top,
                           clip:.init(minX:0,minY:top-h,maxX:0.502*w,maxY:top)),
                     .init(name:r.paths[1],scaleX:em/1000,scaleY:em/1000,x:w-400*em,top:top,
                           clip:.init(minX:0.498*w,minY:top-h,maxX:w,maxY:top))]
        }
        return .init(width:w,height:top,depth:max(0,h-top),paths:paths)
    }
    static func height(_ command: StretchArrowCommand, em: Double) -> Double { recipe(command).height * em }
}
