#if os(macOS)
import SwiftUI
import AppKit
import SwiftMathGallery

/// `swift run swift-math-gallery` opens the gallery as a Mac app.
@main
struct GalleryMacApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        WindowGroup("SwiftMath Gallery") {
            GalleryView().frame(minWidth: 820, minHeight: 560)
        }
        .defaultSize(width: 1320, height: 880)
        .commands { GalleryCommands() }
    }
}

/// A command-line executable starts as a background process; make it a
/// regular app with a Dock icon and bring its window to the front.
@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
}
#else
@main
enum GalleryMacApp {
    static func main() { print("Open App/SwiftMathGallery.xcodeproj to run the gallery on iPad and iPhone.") }
}
#endif
