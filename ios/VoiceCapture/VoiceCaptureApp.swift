import SwiftUI

@main
struct VoiceCaptureApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var loc = Localizer.shared

    init() {
        NotificationManager.shared.requestAuthorization()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(loc)
                .tint(Theme.primary)
                .id(loc.lang)
        }
    }
}
