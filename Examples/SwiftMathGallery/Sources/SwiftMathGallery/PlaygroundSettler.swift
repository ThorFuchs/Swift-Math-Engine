import SwiftUI

/// What one playground action works on: the source, style and size as they
/// were at that moment, together, so an action never mixes an older source
/// with a newer style.
struct PlaygroundSnapshot: Hashable, Sendable {
    /// Grows with every snapshot, so later work can tell it is newer.
    let revision: Int
    let source: String
    let display: Bool
    /// The gallery's point size.
    let pointSize: Double
    /// The playground's size relative to ``pointSize``.
    let scale: Double

    /// The size the playground draws at.
    var drawnSize: Double { pointSize * scale }

    func key(_ font: GalleryFont) -> FormulaKey {
        FormulaKey(source: source, display: display, font: font, pointSize: drawnSize)
    }

    func export(_ format: ExportFormat, font: GalleryFont) -> ExportRequest {
        ExportRequest(source: source, display: display, font: font, pointSize: drawnSize, format: format)
    }

    /// The formula the inspector describes for this snapshot.
    var inspected: InspectedFormula {
        InspectedFormula(id: "playground", source: source, display: display, scale: scale)
    }
}

/// Keeps the playground's preview a moment behind the typing, so drawing
/// doesn't slow it down, while every action reads what is typed now.
///
/// Only the preview waits: ``settled`` follows the source once typing pauses
/// for the delay. Inspect and Export take a ``snapshot(of:)`` of the live
/// state instead. Work that finishes out of order is dropped: a settle that
/// a newer one has replaced never shows, and ``publishes(_:)`` refuses a
/// snapshot older than one already published.
@MainActor @Observable final class PlaygroundSettler {
    typealias Sleep = @Sendable (Duration) async throws -> Void

    static let defaultDelay: Duration = .milliseconds(250)

    /// The source the preview draws: the typed source once typing pauses.
    private(set) var settled = ""
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var latestSettle = 0
    @ObservationIgnored private var latestPublished = 0
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private let pause: Sleep

    /// - Parameters:
    ///   - delay: How long typing pauses before the preview follows.
    ///   - sleep: Waits for a duration; tests pass one they control.
    init(delay: Duration = PlaygroundSettler.defaultDelay,
         sleep: @escaping Sleep = { try await Task.sleep(for: $0) }) {
        self.delay = delay
        self.pause = sleep
    }

    /// A snapshot of the given state with the next revision.
    func snapshot(source: String, display: Bool, pointSize: Double,
                  scale: Double = GalleryModel.playgroundScale) -> PlaygroundSnapshot {
        revision += 1
        return PlaygroundSnapshot(revision: revision, source: source, display: display,
                                  pointSize: pointSize, scale: scale)
    }

    /// A snapshot of what the playground holds now, not of the preview.
    func snapshot(of model: GalleryModel) -> PlaygroundSnapshot {
        snapshot(source: model.playgroundSource, display: model.playgroundDisplay, pointSize: model.pointSize)
    }

    /// The preview's snapshot: the settled source with the given style and
    /// size, for work that describes what the preview shows.
    func settledSnapshot(of model: GalleryModel) -> PlaygroundSnapshot {
        snapshot(source: settled, display: model.playgroundDisplay, pointSize: model.pointSize)
    }

    /// Lets the preview follow a snapshot's source after the delay; at once
    /// when the preview is empty. Nothing changes if the task is cancelled
    /// or a newer settle starts meanwhile.
    ///
    /// - Returns: Whether the preview now shows the snapshot's source.
    @discardableResult
    func settle(_ snapshot: PlaygroundSnapshot, animation: Animation? = nil) async -> Bool {
        latestSettle = max(latestSettle, snapshot.revision)
        if !settled.isEmpty {
            do { try await pause(delay) } catch { return false }
        }
        guard !Task.isCancelled, snapshot.revision == latestSettle else { return false }
        withAnimation(animation) { settled = snapshot.source }
        return true
    }

    /// Whether work for a snapshot may show its result: not when work for
    /// a newer snapshot already has. A snapshot that may is then the newest
    /// published one.
    func publishes(_ snapshot: PlaygroundSnapshot) -> Bool {
        guard snapshot.revision > latestPublished else { return false }
        latestPublished = snapshot.revision
        return true
    }
}

extension GalleryModel {
    /// Shows a playground snapshot in the inspector, at the playground's size.
    func inspect(_ snapshot: PlaygroundSnapshot) {
        inspect(snapshot.source, display: snapshot.display, id: snapshot.inspected.id, scale: snapshot.scale)
    }
}
