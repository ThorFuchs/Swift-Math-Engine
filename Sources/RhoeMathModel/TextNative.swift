/// A measured space in one exact prepared compatibility-font closure. Only a
/// package provider may issue this value after checking the actual font bytes.
public struct PreparedTextSpace: Sendable {
    public let resources: FontClosure
    public let font: FontID
    public let glyph: GlyphID
    public let advanceEm: Double
    package init(resources: FontClosure, font: FontID, glyph: GlyphID, advanceEm: Double) throws {
        guard resources.fonts.contains(where: { $0.id == font }), glyph.rawValue != 0,
              advanceEm.isFinite, advanceEm > 0, advanceEm <= 4 else {
            throw ContractError.invalid("Invalid measured text-space resource")
        }
        self.resources = resources; self.font = font; self.glyph = glyph; self.advanceEm = advanceEm
    }
}

/// Explicit live text-native request; inspection/decoded drafts cannot create
/// the authenticated compilation it contains. The resource closure remains
/// the exact observed pinned compatibility-font closure.
public struct TextKaTeXLayoutRequest: Sendable {
    public let compilation: AuthenticatedTextCompilation
    public let space: PreparedTextSpace
    public let nominalSize: DrawingPoints
    public let overflow: OverflowPolicy
    public init(compilation: AuthenticatedTextCompilation, space: PreparedTextSpace,
                nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded) throws {
        guard nominalSize.value > 0 else { throw ContractError.invalid("Nominal text size must be positive") }
        try overflow.validate()
        self.compilation = compilation; self.space = space; self.nominalSize = nominalSize; self.overflow = overflow
    }
}

public protocol TextKaTeXLayingOut {
    func layoutTextKaTeX(_ request: TextKaTeXLayoutRequest) throws -> NativeOutcome
}

/// Additional, explicitly selected text-style preparation. Each blank is
/// measured in its actual font; unavailable faces remain unavailable.
/// One native observation from an exact selected text face. This is not a
/// shaping result; each record is tied to its resource and literal scalar.
public struct PreparedStyledTextGlyph: Sendable {
    public let font: FontID
    public let scalar: UInt32
    /// Logical KaTeX text metric lookup, distinct from the physical glyph.
    public let compatibilityMetricScalar: UInt32
    public let glyph: GlyphID
    public let advanceEm, inkX, inkY, inkWidth, inkHeight: Double
    package init(font: FontID, scalar: UInt32, glyph: GlyphID, advanceEm: Double,
                 inkX: Double, inkY: Double, inkWidth: Double, inkHeight: Double,
                 sharedV8Accent: Bool = false, sharedV9Accent: Bool = false,
                 sharedV11Dotless: Bool = false, sharedV12Accents: Bool = false, sharedV15Symbols: Bool = false,
                 compatibilityMetricScalar: UInt32? = nil) throws {
        let metricScalar = compatibilityMetricScalar ?? scalar
        guard ((33...126).contains(scalar) || scalar == 0x00a3 || (sharedV8Accent && SharedTextUnicodeV8.accentScalars.contains(scalar)) || (sharedV9Accent && SharedTextUnicodeV9.accentScalars.contains(scalar)) || (sharedV11Dotless && SharedTextUnicodeV11.dotlessScalars.contains(scalar)) || (sharedV12Accents && SharedTextUnicodeV12.addedAccentScalars.contains(scalar)) || (sharedV15Symbols && (SharedTextUnicodeV15.symbolScalars.contains(scalar) || SharedTextUnicodeV15.additionalAccentScalars.contains(scalar)))),
              (metricScalar == scalar || (sharedV11Dotless && SharedTextUnicodeV11.dotlessScalars.contains(scalar) && metricScalar == 77)), glyph.rawValue != 0,
              [advanceEm, inkX, inkY, inkWidth, inkHeight].allSatisfy(\.isFinite),
              advanceEm >= 0, inkWidth >= 0, inkHeight >= 0 else {
            throw ContractError.invalid("Invalid measured styled text glyph")
        }
        self.font = font; self.scalar = scalar; self.compatibilityMetricScalar = metricScalar; self.glyph = glyph; self.advanceEm = advanceEm
        self.inkX = inkX; self.inkY = inkY; self.inkWidth = inkWidth; self.inkHeight = inkHeight
    }
}

public struct PreparedStyledTextSpaces: Sendable {
    public let resources: FontClosure
    public let unicodeSelection: Bool
    public let sharedV8Accents: Bool
    public let sharedV9Accents: Bool
    public let sharedV11Dotless: Bool
    public let sharedV12Accents: Bool
    private let spaces: [FontID: PreparedTextSpace]
    private let glyphs: [FontID: [UInt32: PreparedStyledTextGlyph]]
    package init(resources: FontClosure, spaces: [FontID: PreparedTextSpace],
                 glyphs: [FontID: [UInt32: PreparedStyledTextGlyph]], unicodeSelection: Bool = false,
                 sharedV8Accents: Bool = false, sharedV9Accents: Bool = false, sharedV11Dotless: Bool = false,
                 sharedV12Accents: Bool = false) throws {
        guard !(sharedV8Accents && sharedV9Accents), (!sharedV11Dotless || sharedV9Accents), (!sharedV12Accents || sharedV11Dotless), !spaces.isEmpty, Set(glyphs.keys) == Set(spaces.keys),
              spaces.allSatisfy({ $0.key == $0.value.font && $0.value.resources == resources }),
              glyphs.allSatisfy({ face, records in records.allSatisfy({ $0.key == $0.value.scalar && $0.value.font == face && (unicodeSelection || $0.key != 0x00a3) && (sharedV8Accents || sharedV9Accents || !SharedTextUnicodeV8.accentScalars.contains($0.key)) && (sharedV9Accents || !SharedTextUnicodeV9.addedAccentScalars.contains($0.key)) && (sharedV11Dotless || !SharedTextUnicodeV11.dotlessScalars.contains($0.key)) && (sharedV12Accents || !SharedTextUnicodeV12.addedAccentScalars.contains($0.key)) }) }) else {
            throw ContractError.invalid("Styled text spaces differ from their exact font closure")
        }
        self.resources = resources; self.spaces = spaces; self.glyphs = glyphs; self.unicodeSelection = unicodeSelection; self.sharedV8Accents = sharedV8Accents; self.sharedV9Accents = sharedV9Accents; self.sharedV11Dotless = sharedV11Dotless; self.sharedV12Accents = sharedV12Accents
    }
    public func space(for font: FontID) -> PreparedTextSpace? { spaces[font] }
    public func glyph(_ scalar: UInt32, for font: FontID) -> PreparedStyledTextGlyph? { glyphs[font]?[scalar] }
}

public struct TextKaTeXStyledRequest: Sendable {
    public let compilation: AuthenticatedTextCompilation
    public let spaces: PreparedStyledTextSpaces
    public let nominalSize: DrawingPoints
    public let overflow: OverflowPolicy
    public init(compilation: AuthenticatedTextCompilation, spaces: PreparedStyledTextSpaces,
                nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded) throws {
        guard nominalSize.value > 0 else { throw ContractError.invalid("Nominal text size must be positive") }
        try overflow.validate()
        self.compilation = compilation; self.spaces = spaces; self.nominalSize = nominalSize; self.overflow = overflow
    }
}

public protocol TextKaTeXStyledLayingOut {
    func layoutStyledTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome
}

public protocol TextKaTeXUnicodeLayingOut {
    func layoutUnicodeTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome
}

/// Explicit V3 text-accent route; older text selections remain unchanged.
public protocol TextKaTeXAccentLayingOut {
    func layoutAccentTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome
}
