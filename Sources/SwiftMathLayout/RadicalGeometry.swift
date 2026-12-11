// Derived from pinned KaTeX src/svgGeometry.ts (MIT), extraVinculum = 0.
// Copyright (c) 2013-2020 Khan Academy and other contributors.
// See ThirdParty/KaTeX/Source/LICENSE. SVG shorthand expanded to absolute cubics.
// Source SHA256: ef252fb6007a382c47bcd01852c168ad96b577d046872e5b4bc0b18f4a75718f
import SwiftMathModel

enum RadicalGeometry {
    private enum Segment { case move(Double, Double), line(Double, Double), cubic(Double, Double, Double, Double, Double, Double), close }
    private static let paths: [[Segment]] = [
        [ // sqrtMain
            .move(95, 702),
            .cubic(92.3, 702, 87.83, 699.3, 81.5, 694),
            .cubic(75.7, 688.7, 72, 684, 72, 680),
            .cubic(72, 678, 72.3, 676.7, 73, 676),
            .cubic(74.3, 673.3, 96.83, 655.3, 140.5, 622),
            .cubic(184.7, 588.7, 206.3, 571.7, 207, 571),
            .cubic(208.3, 569.7, 210, 569, 212, 569),
            .cubic(216.7, 569, 220.7, 572.3, 224, 579),
            .cubic(227.3, 585.7, 397, 957, 397, 957),
            .cubic(397.7, 957, 432.3, 886, 501, 744),
            .cubic(569.7, 602, 638.5, 459, 707.5, 315),
            .cubic(776.5, 171, 812, 97.3, 814, 94),
            .line(814, 94),
            .cubic(819.3, 84.7, 826, 80, 834, 80),
            .line(400000, 80),
            .line(400000, 120),
            .line(845.2724, 120),
            .cubic(845.2724, 120, 620.0004, 587, 620.0004, 587),
            .cubic(620.0004, 587, 385.0004, 1073, 385.0004, 1073),
            .cubic(382.3004, 1077.7, 376.0004, 1080, 366.0004, 1080),
            .cubic(360.0004, 1080, 356.0004, 1079, 354.0004, 1077),
            .cubic(352.0004, 1075, 160.0004, 655, 160.0004, 655),
            .cubic(160.0004, 655, 95.0004, 702, 95.0004, 702),
            .close,
            .move(834, 80),
            .line(400834, 80),
            .line(400834, 120),
            .line(834, 120),
            .close,
        ],
        [ // sqrtSize1
            .move(263, 681),
            .cubic(263.7, 681, 281, 720.7, 315, 800),
            .cubic(349, 879.3, 383.167, 958.7, 417.5, 1038),
            .cubic(451.8, 1117.3, 469.3, 1157.3, 470, 1158),
            .cubic(810, 453.3, 980.7, 97.7, 982, 91),
            .line(982, 91),
            .cubic(986.7, 83.7, 993, 80, 1001, 80),
            .line(40000, 80),
            .line(40000, 120),
            .line(1012.3, 120),
            .cubic(1012.3, 120, 741, 687, 741, 687),
            .cubic(702.3, 767.7, 657, 862, 605, 970),
            .cubic(553, 1078, 515.833, 1155.3, 493.5, 1202),
            .cubic(471.2, 1248.7, 459.7, 1272.3, 459, 1273),
            .cubic(454.3, 1277.7, 446.7, 1280, 436, 1280),
            .cubic(425.3, 1280, 424, 1279, 424, 1279),
            .cubic(424, 1279, 315, 1026, 315, 1026),
            .cubic(242.3, 858, 205.7, 774, 205, 774),
            .cubic(194.3, 782, 183, 790.7, 171, 800),
            .cubic(149, 817.3, 137.7, 826, 137, 826),
            .cubic(136.3, 826, 111, 800, 111, 800),
            .cubic(111, 800, 187, 741, 187, 741),
            .cubic(187, 741, 263, 681, 263, 681),
            .close,
            .move(1001, 80),
            .line(401001, 80),
            .line(401001, 120),
            .line(1001, 120),
            .close,
        ],
        [ // sqrtSize2
            .move(983, 90),
            .line(983, 90),
            .cubic(987, 83.3, 993, 80, 1001, 80),
            .line(400000, 80),
            .line(400000, 120),
            .line(1013.1, 120),
            .cubic(1013.1, 120, 929.7, 388, 749, 960),
            .cubic(568.3, 1532, 472, 1836.3, 460, 1873),
            .cubic(455.3, 1877.7, 447.3, 1880, 436, 1880),
            .cubic(424.7, 1880, 424, 1880, 424, 1880),
            .cubic(422.7, 1876.7, 420.3, 1868.3, 417, 1855),
            .cubic(381.7, 1729.7, 310.3, 1481.7, 203, 1111),
            .cubic(193, 1123, 182, 1136, 170, 1150),
            .cubic(158, 1164, 138, 1189, 138, 1189),
            .cubic(132, 1183.7, 123, 1175, 111, 1163),
            .cubic(99, 1151, 136, 1133, 136, 1133),
            .cubic(162.7, 1100.3, 188, 1070, 212, 1042),
            .cubic(236, 1014, 264, 982, 264, 982),
            .cubic(264, 982, 472, 1704, 472, 1704),
            .cubic(528, 1528.7, 598.3, 1306.7, 683, 1038),
            .cubic(767.7, 769.3, 836.8, 549.8, 890.5, 379.5),
            .cubic(944.2, 209.2, 975, 112.7, 983, 90),
            .close,
            .move(1001, 80),
            .line(401001, 80),
            .line(401001, 120),
            .line(1001, 120),
            .close,
        ],
        [ // sqrtSize3
            .move(424, 2478),
            .cubic(422.7, 2477.3, 385.5, 2306, 312.5, 1964),
            .cubic(239.5, 1622, 202.7, 1450.7, 202, 1450),
            .cubic(202, 1448, 191.3, 1464.3, 170, 1499),
            .cubic(165.3, 1506.3, 160.2, 1514.7, 154.5, 1524),
            .cubic(148.8, 1533.3, 144.7, 1540, 142, 1544),
            .cubic(139.3, 1548, 137, 1551, 137, 1551),
            .cubic(133, 1547.7, 128.7, 1543.3, 124, 1538),
            .cubic(119.3, 1532.7, 111, 1525, 111, 1525),
            .cubic(111, 1525, 187, 1403, 187, 1403),
            .cubic(187, 1403, 264, 1282, 264, 1282),
            .cubic(264, 1282, 473, 2250, 473, 2250),
            .cubic(473, 2248, 557.7, 1888.3, 727, 1171),
            .cubic(896.3, 453.7, 981.7, 93.3, 983, 90),
            .line(983, 90),
            .cubic(987, 83.3, 993, 80, 1001, 80),
            .line(400000, 80),
            .line(400000, 120),
            .line(1014.6, 120),
            .cubic(1014.6, 120, 927.3, 498.7, 742, 1286),
            .cubic(556.7, 2073.3, 462.7, 2468.3, 460, 2471),
            .cubic(458, 2477, 450, 2480, 436, 2480),
            .cubic(428, 2480, 424, 2479.3, 424, 2478),
            .close,
            .move(1001, 80),
            .line(401001, 80),
            .line(401001, 120),
            .line(1001, 120),
            .close,
        ],
        [ // sqrtSize4
            .move(473, 2793),
            .cubic(812.3, 993.7, 982.3, 93, 983, 91),
            .line(983, 91),
            .cubic(986.3, 83.7, 992.3, 80, 1001, 80),
            .line(400000, 80),
            .line(400000, 120),
            .line(1017.7, 120),
            .cubic(1017.7, 120, 927.2, 598, 741.5, 1586),
            .cubic(555.8, 2574, 462, 3069, 460, 3071),
            .cubic(458, 3077, 450, 3080, 436, 3080),
            .cubic(428, 3080, 424, 3079.3, 424, 3078),
            .cubic(424, 3076.7, 418.7, 3046, 408, 2986),
            .cubic(357.3, 2692.7, 288.3, 2292.7, 201, 1786),
            .cubic(201, 1784.7, 195.7, 1794.7, 185, 1816),
            .cubic(174.3, 1837.3, 163.7, 1858.7, 153, 1880),
            .cubic(142.3, 1901.3, 137, 1913, 137, 1913),
            .cubic(137, 1913, 111, 1887, 111, 1887),
            .cubic(111, 1887, 187, 1734, 187, 1734),
            .cubic(187, 1734, 264, 1583, 264, 1583),
            .cubic(264.7, 1583.7, 299.7, 1785, 369, 2187),
            .cubic(436.3, 2587.7, 471, 2789.7, 473, 2793),
            .close,
            .move(1001, 80),
            .line(401001, 80),
            .line(401001, 120),
            .line(1017.7, 120),
            .close,
        ],
    ]
    private static let bounds: [(Double, Double, Double)] = [
        (72, 80, 1080),
        (111, 80, 1280),
        (108.605191996, 80, 1880),
        (111, 80, 2480),
        (111, 80, 3080),
    ]
    /// `extra` is delimiter.ts's extraVinculum in ems: the vinculum grows down
    /// by it and the surd moves down with it.
    static func ink(shape: Int, width: Double, em: Double, top: Double, extra: Double = 0) -> Ink {
        let b = bounds[shape]
        return .init(minX: b.0 * em / 1000, minY: top - (b.2 + 1000 * extra - 80) * em / 1000,
                     maxX: width, maxY: top - (b.1 - 80) * em / 1000)
    }
    static func path(shape: Int, width: Double, em: Double, x: Double, top: Double, extra: Double = 0) throws -> [PathElement] {
        func point(_ px: Double, _ py: Double) throws -> MathPoint {
            // Pinned paths' long horizontal tails are clipped at the radical box width.
            try .init(x: DrawingPoints(x + min(px * em / 1000, width)),
                      y: DrawingPoints(top - (py - 80) * em / 1000))
        }
        let segments = extra > 0 ? try thickened(shape, extra: 1000 * extra) : paths[shape]
        return try segments.map {
            switch $0 {
            case .move(let x, let y): return .move(try point(x, y))
            case .line(let x, let y): return .line(try point(x, y))
            case .cubic(let x1, let y1, let x2, let y2, let x3, let y3):
                return .cubic(control1: try point(x1, y1), control2: try point(x2, y2), end: try point(x3, y3))
            case .close: return .close
            }
        }
    }

    /// svgGeometry.ts's sqrtMain and sqrtSize1 to sqrtSize4 with an
    /// extraVinculum of `e` viewBox units (hLinePad 80).
    private static func thickened(_ shape: Int, extra: Double) throws -> [Segment] {
        // Whole thousandths of a unit keep every interpolated number out of
        // exponent notation; less than one unit draws as no extra.
        let e = (extra * 1000).rounded() / 1000
        guard e >= 1 else { return paths[shape] }
        let source: String
        switch shape {
        case 0: source = """
            M95,\(702 + e)c-2.7,0,-7.17,-2.7,-13.5,-8c-5.8,-5.3,-9.5,-10,-9.5,-14
            c0,-2,0.3,-3.3,1,-4c1.3,-2.7,23.83,-20.7,67.5,-54
            c44.2,-33.3,65.8,-50.3,66.5,-51c1.3,-1.3,3,-2,5,-2c4.7,0,8.7,3.3,12,10
            s173,378,173,378c0.7,0,35.3,-71,104,-213c68.7,-142,137.5,-285,206.5,-429
            c69,-144,104.5,-217.7,106.5,-221
            l\(e / 2.075) -\(e)c5.3,-9.3,12,-14,20,-14
            H400000v\(40 + e)H845.2724
            s-225.272,467,-225.272,467s-235,486,-235,486c-2.7,4.7,-9,7,-19,7
            c-6,0,-10,-1,-12,-3s-194,-422,-194,-422s-65,47,-65,47z
            M\(834 + e) 80h400000v\(40 + e)h-400000z
            """
        case 1: source = """
            M263,\(681 + e)c0.7,0,18,39.7,52,119
            c34,79.3,68.167,158.7,102.5,238c34.3,79.3,51.8,119.3,52.5,120
            c340,-704.7,510.7,-1060.3,512,-1067
            l\(e / 2.084) -\(e)c4.7,-7.3,11,-11,19,-11
            H40000v\(40 + e)H1012.3
            s-271.3,567,-271.3,567c-38.7,80.7,-84,175,-136,283c-52,108,-89.167,185.3,-111.5,232
            c-22.3,46.7,-33.8,70.3,-34.5,71c-4.7,4.7,-12.3,7,-23,7s-12,-1,-12,-1
            s-109,-253,-109,-253c-72.7,-168,-109.3,-252,-110,-252c-10.7,8,-22,16.7,-34,26
            c-22,17.3,-33.3,26,-34,26s-26,-26,-26,-26s76,-59,76,-59s76,-60,76,-60z
            M\(1001 + e) 80h400000v\(40 + e)h-400000z
            """
        case 2: source = """
            M983 \(90 + e)l\(e / 3.13) -\(e)c4,-6.7,10,-10,18,-10 H400000v\(40 + e)
            H1013.1s-83.4,268,-264.1,840c-180.7,572,-277,876.3,-289,913c-4.7,4.7,-12.7,7,-24,7
            s-12,0,-12,0c-1.3,-3.3,-3.7,-11.7,-7,-25c-35.3,-125.3,-106.7,-373.3,-214,-744
            c-10,12,-21,25,-33,39s-32,39,-32,39c-6,-5.3,-15,-14,-27,-26s25,-30,25,-30
            c26.7,-32.7,52,-63,76,-91s52,-60,52,-60s208,722,208,722
            c56,-175.3,126.3,-397.3,211,-666c84.7,-268.7,153.8,-488.2,207.5,-658.5
            c53.7,-170.3,84.5,-266.8,92.5,-289.5z
            M\(1001 + e) 80h400000v\(40 + e)h-400000z
            """
        case 3: source = """
            M424,\(2478 + e)c-1.3,-0.7,-38.5,-172,-111.5,-514c-73,-342,-109.8,-513.3,-110.5,-514
            c0,-2,-10.7,14.3,-32,49c-4.7,7.3,-9.8,15.7,-15.5,25c-5.7,9.3,-9.8,16,-12.5,20
            s-5,7,-5,7c-4,-3.3,-8.3,-7.7,-13,-13s-13,-13,-13,-13s76,-122,76,-122s77,-121,77,-121
            s209,968,209,968c0,-2,84.7,-361.7,254,-1079c169.3,-717.3,254.7,-1077.7,256,-1081
            l\(e / 4.223) -\(e)c4,-6.7,10,-10,18,-10 H400000
            v\(40 + e)H1014.6
            s-87.3,378.7,-272.6,1166c-185.3,787.3,-279.3,1182.3,-282,1185
            c-2,6,-10,9,-24,9c-8,0,-12,-0.7,-12,-2z M\(1001 + e) 80h400000v\(40 + e)h-400000z
            """
        case 4: source = """
            M473,\(2793 + e)c339.3,-1799.3,509.3,-2700,510,-2702 l\(e / 5.298) -\(e)
            c3.3,-7.3,9.3,-11,18,-11 H400000v\(40 + e)H1017.7
            s-90.5,478,-276.2,1466c-185.7,988,-279.5,1483,-281.5,1485c-2,6,-10,9,-24,9
            c-8,0,-12,-0.7,-12,-2c0,-1.3,-5.3,-32,-16,-92c-50.7,-293.3,-119.7,-693.3,-207,-1200
            c0,-1.3,-5.3,8.7,-16,30c-10.7,21.3,-21.3,42.7,-32,64s-16,33,-16,33s-26,-26,-26,-26
            s76,-153,76,-153s77,-151,77,-151c0.7,0.7,35.7,202,105,604c67.3,400.7,102,602.7,104,
            606zM\(1001 + e) 80h400000v\(40 + e)H1017.7z
            """
        default: throw ContractError.invalid("Unknown radical shape")
        }
        return try parse(source)
    }

    /// The SVG path commands KaTeX's surds use: M, H, h, v, l, c, s, z.
    private static func parse(_ source: String) throws -> [Segment] {
        var numbers: [Double] = [], command: Character = " ", segments: [Segment] = []
        var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0, lastControl: (Double, Double)?
        var token = ""
        func flushNumber() throws {
            guard !token.isEmpty else { return }
            guard let value = Double(token) else { throw ContractError.invalid("Invalid radical path number") }
            numbers.append(value); token = ""
        }
        func apply() throws {
            func take(_ count: Int) -> [Double]? {
                guard numbers.count >= count else { return nil }
                defer { numbers.removeFirst(count) }
                return Array(numbers.prefix(count))
            }
            repeat {
                switch command {
                case "M":
                    guard let v = take(2) else { return }
                    x = v[0]; y = v[1]; startX = x; startY = y; segments.append(.move(x, y)); lastControl = nil
                case "H", "h":
                    guard let v = take(1) else { return }
                    x = command == "H" ? v[0] : x + v[0]; segments.append(.line(x, y)); lastControl = nil
                case "v":
                    guard let v = take(1) else { return }
                    y += v[0]; segments.append(.line(x, y)); lastControl = nil
                case "l":
                    guard let v = take(2) else { return }
                    x += v[0]; y += v[1]; segments.append(.line(x, y)); lastControl = nil
                case "c":
                    guard let v = take(6) else { return }
                    segments.append(.cubic(x + v[0], y + v[1], x + v[2], y + v[3], x + v[4], y + v[5]))
                    lastControl = (x + v[2], y + v[3]); x += v[4]; y += v[5]
                case "s":
                    guard let v = take(4) else { return }
                    let first = lastControl.map { (2 * x - $0.0, 2 * y - $0.1) } ?? (x, y)
                    segments.append(.cubic(first.0, first.1, x + v[0], y + v[1], x + v[2], y + v[3]))
                    lastControl = (x + v[0], y + v[1]); x += v[2]; y += v[3]
                default: return
                }
            } while !numbers.isEmpty
        }
        for character in source {
            if character.isLetter {
                try flushNumber(); try apply()
                guard numbers.isEmpty else { throw ContractError.invalid("Dangling radical path numbers") }
                command = character
                if character == "z" { segments.append(.close); x = startX; y = startY; lastControl = nil; command = " " }
            } else if character == "-" {
                try flushNumber(); token = "-"
            } else if character == "." && token.contains(".") {
                try flushNumber(); token = "."
            } else if character.isNumber || character == "." {
                token.append(character)
            } else {
                try flushNumber()
            }
        }
        try flushNumber(); try apply()
        return segments
    }
}
