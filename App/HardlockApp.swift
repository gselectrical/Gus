import Combine
import SwiftUI

@main
struct HardlockApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false
    private let timer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .task { await model.start() }
                .onReceive(timer) { _ in model.tick() }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background:
                        wasInBackground = true
                    case .active:
                        // Only after a real trip to the background: iOS's own permission prompt also
                        // makes the app inactive and active again, and must not trigger another check.
                        if wasInBackground {
                            wasInBackground = false
                            Task { await model.checkAccess() }
                        } else {
                            model.sync()
                        }
                    default:
                        break
                    }
                }
        }
    }
}
