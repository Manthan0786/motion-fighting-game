import SwiftUI

@main
struct MotionTrackerApp: App {
    @StateObject private var model = TrackingViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}