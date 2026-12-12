# API-Review vor 1.0.0-rc.1

Grundlage: die Baselines in `Docs/API/macos/` (fünf Module, 1292 Zeilen inklusive Konformitäten).
Vor 1.0.0 darf jede Minor-Version die API brechen; danach braucht jede Entfernung oder Umbenennung
eine neue Hauptversion. Umbenennen ist also jetzt billig und später teuer.

**Status: umgesetzt.** Alle Empfehlungen wurden so übernommen. A8 heißt jetzt `SwiftMathML`. Abweichung bei A6: `tintsWithPrimary` hat den Default `true`, wie das bisherige kurze Init; `false` hätte das Verhalten bestehender Aufrufer still geändert. Bei C2 ist die Doku ergänzt (`RenderOptions`, README, DocC). Der Abgleich mit KaTeX 0.19.1 zeigt:
- Ein `%`-Kommentar wird ohne Warnung angenommen, wie bei `strict: "ignore"`.
- Akzentuierte Unicode-Buchstaben im Mathemodus (`é` außerhalb von `\text`) lehnen wir als nicht unterstützt ab. KaTeX' Default nimmt sie mit Warnung an. Das ist eine Paritätslücke, kein Strict-Verhalten.

Die Liste der Brüche steht im CHANGELOG unter „Breaking changes before 1.0“.

## A. Namen

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| A1 | 13 öffentliche Typen tragen das Präfix `Headless` (`HeadlessEngine`, `HeadlessRequest`, `HeadlessResult`, `HeadlessFailure`, `HeadlessOutput`, `HeadlessBackend`, `HeadlessMode`, `HeadlessColor`, `HeadlessViewport`, `HeadlessStage`, `HeadlessTextFace`, `HeadlessOpenTypeResources`, `HeadlessOpenTypeFontData`). „Headless“ beschreibt die Entstehung, nicht den Zweck: dieselben Typen stecken hinter `MathView`. | `FormulaRenderer`, `RenderRequest`, `RenderResult`, `RenderFailure`, `OutputFormat`, `MathFont`, (A2), `RGBAColor`, `RenderViewport`, `RenderFailure.Stage`, `TextFace`, `MathFontResources`, `MathFontData` | Übernehmen. Der größte, aber rein mechanische Umbau: CLI, Gallery, Tests, Doku, Baselines. |
| A2 | `HeadlessMode` (display, inline) ist eine Kopie von `MathMode`. | Überall `MathMode`. | Übernehmen. |
| A3 | `HeadlessBudgets` ist nur ein Typalias für `EngineBudgets`. | Alias streichen. | Übernehmen. |
| A4 | `HeadlessBackend.openType` meint STIX Two; `ibmPlex` ist ebenfalls OpenType. Die Gallery nennt es schon „STIX Two“. | `.stixTwo` (zusammen mit `.kaTeXFonts`, `.ibmPlex`). Default von `MathView` bleibt dieser Font. | Übernehmen. |
| A5 | Das Modell hat ein öffentliches `enum Backend` (source, notation, layout, quartz, resources, core): der Teil der Engine, der eine `Diagnostic` meldet. Der Name kollidiert gedanklich mit `HeadlessBackend` (den Fonts), und `quartz` verrät die Implementierung. | `Diagnostic.Component` (in `Diagnostic` geschachtelt), `quartz` → `drawing`. | Übernehmen. |
| A6 | `QuartzPDFArtifact`, `QuartzCoordinates` und `MathDisplayListView` tragen Implementierungsdetails im Namen; die View nimmt ein PDF-Artefakt, keine Display-List. | `RenderedFormula`, `RenderedFormula.Coordinates`, `RenderedFormulaView`; die zwei Initialisierer der View werden einer mit `tintsWithPrimary: Bool = false`. | Übernehmen. |
| A7 | `TrustPolicy` hat ein statisches `commands` (alle vertrauensbedürftigen Befehle) und ein Instanz-`commands` (die vertrauten). Gleicher Name, andere Bedeutung. | Statisches → `TrustPolicy.trustableCommands`. | Übernehmen. |
| A8 | Das Produkt `SwiftMathStructural` (MathML ohne Fonts, portabel) sagt Außenstehenden wenig. | `SwiftMathMathML`, oder lassen und in der Doku erklären. | Deine Wahl: der Name steht in jeder `Package.swift` eines Nutzers. |

## B. Fläche verkleinern

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| B1 | `HeadlessResult` hat drei Revisions-Strings: `compilerProducer`, `rendererRevision`, `mathMLProducer`. Jeder öffentliche String ist ein Versprechen über sein Format. | Zu einem `revision: String` zusammenfassen, das für Cache-Schlüssel gedacht ist und dessen Inhalt nicht dokumentiert wird. | Übernehmen. |
| B2 | `Measure.init`, `MathPoint.init`, `MathRect.init` und `FormulaMetrics.init` sind öffentlich und werfen `ContractError`. Nutzer lesen Metriken, sie bauen sie nicht. | Initialisierer `package`. `ContractError` bleibt nur noch für `validate()` öffentlich. | Übernehmen. |
| B3 | `SourceKey` (documentID, revision) hängt an jedem `SourceSpan`, dazu `documentID` und `revision` am Request. Das stammt aus einem Editor-Modell mit mehreren Dokumenten; bei einer Formel pro Request ist es Ballast. | `SourceSpan` nur mit `start` und `end` (UTF-8-Bytes, wie dokumentiert); `SourceKey` und die zwei Request-Felder fallen weg. | Empfohlen, aber eine Abwägung: Wer Spans aus mehreren Formeln sammelt, verliert die Zuordnung. Alternative: lassen. |
| B4 | Zwei Viewport-Typen: `HeadlessViewport` (Double, auch Linux) und `FormulaViewport` (CoreGraphics, nur Apple). | Beide behalten, aber benennen: `RenderViewport` (portabel) und `RenderedFormula.Viewport` (Apple). | Übernehmen, zusammen mit A1 und A6. |
| B5 | `HeadlessOutput.presentationMathML` erzeugt MathML über die native Engine, parallel zu `MathMLEngine`. | So lassen: ein Einstieg für alle Formate ist bequem. | So lassen. |

## C. RenderOptions (F3-Audit)

| # | Befund | Vorschlag | Empfehlung |
|---|---|---|---|
| C1 | Die Optionen folgen KaTeX: `macros`, `throwOnError`, `errorColor`, `trust`, `colorIsTextColor`, `maxSize`, `minRuleThickness`, `leqno`, `fleqn`, `maxExpand`, `globalGroup`, dazu unser `provenance` (nur MathML). | So lassen. | So lassen. |
| C2 | KaTeX' `strict` fehlt. Wir verhalten uns fest wie eine der KaTeX-Stufen. | Für 1.0 nicht aufnehmen; in der Doku nennen, welches Verhalten gilt. Später als Option ergänzbar, ohne Bruch. | Doku ergänzen. |
| C3 | `errorColor` ist ein Hex-String (wie in KaTeX), Vorder- und Hintergrund im Request dagegen `HeadlessColor`. | Lassen (KaTeX-kompatibel, validiert), oder auf den Farbtyp umstellen. | So lassen. |
| C4 | Der Initialisierer hat zwölf Parameter mit Defaults. Neue Optionen kommen später als neue Eigenschaften mit Default, das bleibt quellkompatibel. | So lassen. | So lassen. |

## D. Danach

- Die Entscheidungen setze ich in einem Durchgang um: Quellen, CLI, Gallery, Tests, DocC, README, CHANGELOG (Abschnitt „Breaking changes before 1.0“), dann neue API-Baselines für Linux und macOS.
- Für A1 bis A7 schlage ich keine veralteten Typaliase vor. Vor 1.0 gibt es noch keine Nutzer mit fester API, und Aliase würden die alten Namen in der 1.0-API festschreiben.
