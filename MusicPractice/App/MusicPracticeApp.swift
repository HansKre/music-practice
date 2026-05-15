import SwiftUI
import AppKit

@main
struct MusicPracticeApp: App {
    @StateObject private var store = ProjectStore()

    init() {
        // Required for SPM-built macOS apps to show GUI
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 900, minHeight: 600)
        }
    }
}
