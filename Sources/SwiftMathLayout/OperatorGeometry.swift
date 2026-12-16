// Compiled finite contours from pinned KaTeX0.19.0 src/svgGeometry.ts (MIT).
// Copyright (c) 2013-2020 Khan Academy and other contributors. See ThirdParty/KaTeX-0.19.1/LICENSE.
// SHA256 ef252fb6007a382c47bcd01852c168ad96b577d046872e5b4bc0b18f4a75718f
// No runtime SVG interpreter or arbitrary outline scaling.
// Floors preserve the valid first contour before the pinned redundant malformed MM suffix.
import SwiftMathModel

enum OperatorPathShape: Int { case oiintSize1, oiintSize2, oiiintSize1, oiiintSize2, lbrack, rbrack, vert, doublevert, lfloor, rfloor, lceil, rceil, lparen, rparen }
enum OperatorGeometry {
    private enum Segment { case move(Double,Double), line(Double,Double), cubic(Double,Double,Double,Double,Double,Double), close }
    private static func segments(_ shape: OperatorPathShape, middle h: Double) -> [Segment] {
        switch shape {
        case .oiintSize1: return [
            .move(512.6,71.6),
            .cubic(785.2,71.6,832.9,178.4,832.9,249.8),
            .cubic(832.9,320.6,785.2,427.4,512.6,427.4),
            .cubic(240,427.4,193.1,320.6,193.1,249.8),
            .cubic(193.1,178.4,240,71.6,512.6,71.6),
            .line(512.6,71.6),
            .close,
            .move(880.7,249.8),
            .cubic(880.7,163.4,819.8,34.4,512.6,34.4),
            .cubic(206.2,34.4,145.3,163.4,145.3,249.8),
            .cubic(145.3,335.6,206.2,464.6,512.6,464.6),
            .cubic(819.8,464.6,880.7,335.6,880.7,249.8),
            .line(880.7,249.8),
            .close,
        ]
        case .oiintSize2: return [
            .move(757.8,100.1),
            .cubic(1142.5,100.1,1208.9,237.7,1208.9,330.1),
            .cubic(1208.9,421.4,1142.5,558.9,757.8,558.9),
            .cubic(371.5,558.9,305.1,421.4,305.1,330.1),
            .cubic(305.1,237.7,371.5,100.1,757.8,100.1),
            .line(757.8,100.1),
            .close,
            .move(1260.2,330.1),
            .cubic(1260.2,218.9,1177.8,52.9,757.8,52.9),
            .cubic(337.8,52.9,253.8,218.9,253.8,330.1),
            .cubic(253.8,440.1,337.8,606.1,757.8,606.1),
            .cubic(1177.8,606.1,1260.2,440.1,1260.2,330.1),
            .close,
        ]
        case .oiiintSize1: return [
            .move(681.4,71.6),
            .cubic(1090.3,71.6,1161.9,178.4,1161.9,249.8),
            .cubic(1161.9,320.6,1090.3,427.4,681.4,427.4),
            .cubic(272.5,427.4,202.1,320.6,202.1,249.8),
            .cubic(202.1,178.4,272.6,71.6,681.4,71.6),
            .line(681.4,71.6),
            .close,
            .move(1207.2,249.8),
            .cubic(1207.2,163.4,1120.4,34.4,681.5,34.4),
            .cubic(243.6,34.4,156.8,163.4,156.8,249.8),
            .cubic(156.8,335.6,243.6,464.6,681.5,464.6),
            .cubic(1120.4,464.6,1207.2,335.6,1207.2,249.8),
            .line(1207.2,249.8),
            .close,
        ]
        case .oiiintSize2: return [
            .move(1021.2,53),
            .cubic(1624.8,53,1729,218.8,1729,330.2),
            .cubic(1729,440.2,1624.8,606,1021.2,606),
            .cubic(415.2,606,311,440.2,311,330.2),
            .cubic(311,218.8,415.2,53,1021.2,53),
            .close,
            .move(1791.6,330.1),
            .cubic(1791.6,198.9,1665.2,2.5,1021.1,2.5),
            .cubic(377,2.5,248.4,198.9,248.4,330.1),
            .cubic(248.4,460.1,377.2,656.5,1021.1,656.5),
            .cubic(1665,656.5,1791.6,460.1,1791.6,330.1),
            .close,
        ]
        case .lbrack: return [
            .move(403,1759),
            .line(403,84),
            .line(666,84),
            .line(666,0),
            .line(319,0),
            .line(319,1759),
            .line(319,1759 + 1 * h),
            .line(319,3518 + 1 * h),
            .line(319,3602 + 1 * h),
            .line(666,3602 + 1 * h),
            .line(666,3518 + 1 * h),
            .line(403,3518 + 1 * h),
            .line(403,1759),
            .close,
            .move(403,1759),
            .line(403,0),
            .line(319,0),
            .line(319,1759),
            .line(319,1759 + 1 * h),
            .line(319,3518 + 1 * h),
            .line(319,3602 + 1 * h),
            .line(403,3602 + 1 * h),
            .line(403,1759),
            .close,
        ]
        case .rbrack: return [
            .move(347,1759),
            .line(347,0),
            .line(0,0),
            .line(0,84),
            .line(263,84),
            .line(263,1759),
            .line(263,1759 + 1 * h),
            .line(263,3518 + 1 * h),
            .line(0,3518 + 1 * h),
            .line(0,3602 + 1 * h),
            .line(347,3602 + 1 * h),
            .line(347,1759),
            .close,
            .move(347,1759),
            .line(347,0),
            .line(263,0),
            .line(263,1759),
            .line(263,1759 + 1 * h),
            .line(263,3518 + 1 * h),
            .line(347,3518 + 1 * h),
            .line(347,1759),
            .close,
        ]
        case .vert: return [
            .move(145,15),
            .line(145,600),
            .line(145,600 + 1 * h),
            .line(145,1185 + 1 * h),
            .cubic(147.667,1195 + 1 * h,154.667,1200 + 1 * h,166,1200 + 1 * h),
            .cubic(176,1200 + 1 * h,182.667,1195 + 1 * h,186,1185 + 1 * h),
            .line(186,600 + 1 * h),
            .line(186,600),
            .line(186,15),
            .cubic(183.333,5,176.333,0,165,0),
            .cubic(155,0,148.333,5,145,15),
            .close,
            .move(188,15),
            .line(145,15),
            .line(145,600),
            .line(145,600 + 1 * h),
            .line(145,1185 + 1 * h),
            .line(188,1185 + 1 * h),
            .line(188,15),
            .close,
        ]
        case .doublevert: return [
            .move(145,15),
            .line(145,600),
            .line(145,600 + 1 * h),
            .line(145,1185 + 1 * h),
            .cubic(147.667,1195 + 1 * h,154.667,1200 + 1 * h,166,1200 + 1 * h),
            .cubic(176,1200 + 1 * h,182.667,1195 + 1 * h,186,1185 + 1 * h),
            .line(186,600 + 1 * h),
            .line(186,600),
            .line(186,15),
            .cubic(183.333,5,176.333,0,165,0),
            .cubic(155,0,148.333,5,145,15),
            .close,
            .move(188,15),
            .line(145,15),
            .line(145,600),
            .line(145,600 + 1 * h),
            .line(145,1185 + 1 * h),
            .line(188,1185 + 1 * h),
            .line(188,15),
            .close,
            .move(367,15),
            .line(367,600),
            .line(367,600 + 1 * h),
            .line(367,1185 + 1 * h),
            .cubic(369.667,1195 + 1 * h,376.667,1200 + 1 * h,388,1200 + 1 * h),
            .cubic(398,1200 + 1 * h,404.667,1195 + 1 * h,408,1185 + 1 * h),
            .line(408,600 + 1 * h),
            .line(408,600),
            .line(408,15),
            .cubic(405.333,5,398.333,0,387,0),
            .cubic(377,0,370.333,5,367,15),
            .close,
            .move(410,15),
            .line(367,15),
            .line(367,600),
            .line(367,600 + 1 * h),
            .line(367,1185 + 1 * h),
            .line(410,1185 + 1 * h),
            .line(410,15),
            .close,
        ]
        case .lfloor: return [
            .move(319,602),
            .line(319,0),
            .line(403,0),
            .line(403,602),
            .line(403,602 + 1 * h),
            .line(403,2317 + 1 * h),
            .line(666,2317 + 1 * h),
            .line(666,2401 + 1 * h),
            .line(319,2401 + 1 * h),
            .line(319,602),
            .close,
        ]
        case .rfloor: return [
            .move(319,602),
            .line(319,0),
            .line(403,0),
            .line(403,602),
            .line(403,602 + 1 * h),
            .line(403,2401 + 1 * h),
            .line(0,2401 + 1 * h),
            .line(0,2317 + 1 * h),
            .line(319,2317 + 1 * h),
            .line(319,602),
            .close,
        ]
        case .lceil: return [
            .move(403,1759),
            .line(403,84),
            .line(666,84),
            .line(666,0),
            .line(319,0),
            .line(319,1759),
            .line(319,1759 + 1 * h),
            .line(319,2361 + 1 * h),
            .line(403,2361 + 1 * h),
            .line(403,1759),
            .close,
            .move(403,1759),
            .line(403,0),
            .line(319,0),
            .line(319,1759),
            .line(319,1759 + 1 * h),
            .line(319,2361 + 1 * h),
            .line(403,2361 + 1 * h),
            .line(403,1759),
            .close,
        ]
        case .rceil: return [
            .move(347,1759),
            .line(347,0),
            .line(0,0),
            .line(0,84),
            .line(263,84),
            .line(263,1759),
            .line(263,1759 + 1 * h),
            .line(263,2361 + 1 * h),
            .line(347,2361 + 1 * h),
            .line(347,1759),
            .close,
            .move(347,1759),
            .line(347,0),
            .line(263,0),
            .line(263,1759),
            .line(263,1759 + 1 * h),
            .line(263,2361 + 1 * h),
            .line(347,2361 + 1 * h),
            .line(347,1759),
            .close,
        ]
        case .lparen: return [
            .move(863,9),
            .cubic(863,7,861,4,857,0),
            .cubic(857,0,840,0,840,0),
            .cubic(827.3,0,820.7,0.3,820,1),
            .cubic(814.7,6.3,809.7,12,805,18),
            .cubic(562.3,312.7,409.7,700,347,1180),
            .cubic(325.7,1343.3,313.7,1529,311,1737),
            .line(311,1821 + 1 * h),
            .cubic(311.2,1827 + 1 * h,311,1847 + 1 * h,311,1881 + 1 * h),
            .cubic(313,2040.3 + 1 * h,321,2191.7 + 1 * h,335,2335 + 1 * h),
            .cubic(388.3,2863 + 1 * h,545,3284.7 + 1 * h,805,3600 + 1 * h),
            .cubic(809.7,3606 + 1 * h,814.7,3611.7 + 1 * h,820,3617 + 1 * h),
            .cubic(820.7,3617.7 + 1 * h,827,3618 + 1 * h,839,3618 + 1 * h),
            .cubic(839,3618 + 1 * h,857,3618 + 1 * h,857,3618 + 1 * h),
            .cubic(861,3614 + 1 * h,863,3611 + 1 * h,863,3609 + 1 * h),
            .cubic(863,3606.3 + 1 * h,859.7,3600.3 + 1 * h,853,3591 + 1 * h),
            .cubic(717.7,3398.3 + 1 * h,617.5,3176.7 + 1 * h,552.5,2926 + 1 * h),
            .cubic(487.5,2675.3 + 1 * h,450,2381.3 + 1 * h,440,2044 + 1 * h),
            .cubic(438,1940 + 1 * h,437,1877 + 1 * h,437,1855 + 1 * h),
            .line(437,1763),
            .cubic(437,1600.3,442.7,1449,454,1309),
            .cubic(474.7,1037,517.7,796,583,586),
            .cubic(648.3,376,738.3,189.7,853,27),
            .cubic(859.7,17.7,863,11.7,863,9),
            .close,
        ]
        case .rparen: return [
            .move(76,0),
            .cubic(59.3,0,51,3,51,9),
            .cubic(51,11,53,15.3,57,22),
            .cubic(78.3,50.7,99.3,82.3,120,117),
            .cubic(216.7,273.7,292.8,449.5,348.5,644.5),
            .cubic(404.2,839.5,441.3,1061,460,1309),
            .cubic(471.3,1448.3,477,1599.7,477,1763),
            .cubic(477,1791,478.7,1806,480.3,1808),
            .line(480.3,1817 + 1 * h),
            .cubic(477.3,1821 + 1 * h,477,1833.7 + 1 * h,477,1855 + 1 * h),
            .cubic(477,2017 + 1 * h,471.3,2168.7 + 1 * h,460,2310 + 1 * h),
            .cubic(441.3,2558 + 1 * h,404.2,2779.3 + 1 * h,348.5,2974 + 1 * h),
            .cubic(292.8,3168.7 + 1 * h,216.7,3344.3 + 1 * h,120,3501 + 1 * h),
            .cubic(99.3,3535.7 + 1 * h,78.3,3567.3 + 1 * h,57,3596 + 1 * h),
            .cubic(55,3599.3 + 1 * h,53,3603 + 1 * h,51,3607 + 1 * h),
            .cubic(51,3614.3 + 1 * h,56.7,3618 + 1 * h,68,3618 + 1 * h),
            .cubic(68,3618 + 1 * h,79,3618 + 1 * h,79,3618 + 1 * h),
            .cubic(88.3,3618 + 1 * h,93.3,3617.7 + 1 * h,94,3617 + 1 * h),
            .cubic(99.3,3611.7 + 1 * h,104.3,3606 + 1 * h,109,3600 + 1 * h),
            .cubic(351.7,3305.3 + 1 * h,504.3,2918.3 + 1 * h,567,2439 + 1 * h),
            .cubic(588.3,2274.3 + 1 * h,600.3,2088.3 + 1 * h,603,1881 + 1 * h),
            .line(603,1737),
            .cubic(601,1577.7,593,1426.3,579,1283),
            .cubic(525.7,755,369,333.3,109,18),
            .cubic(104.3,12,99.3,6.3,94,1),
            .cubic(93.3,0.3,87.3,0,76,0),
            .close,
        ]
        }
    }
    // Conservative convex-hull bounds; never claim a pixel comparison from these.
    static func ink(shape: OperatorPathShape, middle: Double = 0, em: Double, x: Double, top: Double) -> Ink {
        var xs: [Double] = [], ys: [Double] = []
        for segment in segments(shape, middle: middle) {
            switch segment {
            case .move(let a,let b), .line(let a,let b): xs.append(a); ys.append(b)
            case .cubic(let a,let b,let c,let d,let e,let f): xs += [a,c,e]; ys += [b,d,f]
            case .close: break
            }
        }
        return .init(minX: x + (xs.min() ?? 0) * em / 1000, minY: top - (ys.max() ?? 0) * em / 1000, maxX: x + (xs.max() ?? 0) * em / 1000, maxY: top - (ys.min() ?? 0) * em / 1000)
    }
    static func path(shape: OperatorPathShape, middle: Double = 0, em: Double, x: Double, top: Double) throws -> [PathElement] {
        var values: [PathElement] = []
        func p(_ a: Double, _ b: Double) throws -> MathPoint { try .init(x: DrawingPoints(x + a * em / 1000), y: DrawingPoints(top - b * em / 1000)) }
        for segment in segments(shape, middle: middle) {
            switch segment {
            case .move(let a,let b): values.append(.move(try p(a,b)))
            case .line(let a,let b): values.append(.line(try p(a,b)))
            case .cubic(let a,let b,let c,let d,let e,let f): values.append(.cubic(control1: try p(a,b), control2: try p(c,d), end: try p(e,f)))
            case .close: values.append(.close)
            }
        }
        return values
    }
}
