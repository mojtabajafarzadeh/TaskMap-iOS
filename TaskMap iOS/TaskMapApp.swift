import SwiftUI
import UIKit

@main
struct TaskMapApp: App {
    @State private var store: TaskStore
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FontRegistrar.register()
        _store = State(initialValue: TaskStore())
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(\.layoutDirection, .rightToLeft)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refreshToday()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    store.refreshToday()
                }
        }
    }
}
