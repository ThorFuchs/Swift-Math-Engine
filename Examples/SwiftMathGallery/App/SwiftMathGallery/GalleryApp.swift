import SwiftUI
import SwiftMathGallery

/// SwiftMath Gallery on iPad, iPhone and Mac.
@main
struct GalleryApp: App {
    var body: some Scene {
        WindowGroup {
            GalleryView()
        }
        #if os(macOS)
        .defaultSize(width: 1320, height: 880)
        #endif
        .commands { GalleryCommands() }
    }
}
