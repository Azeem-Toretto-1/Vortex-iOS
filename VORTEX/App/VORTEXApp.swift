import SwiftUI

@main
struct VORTEXApp: App {
    @UIApplicationDelegateAdaptor(VortexAppDelegate.self) private var appDelegate
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            MainTabView(container: container)
                .preferredColorScheme(.dark)
                .tint(VortexTheme.accent)
        }
    }
}
