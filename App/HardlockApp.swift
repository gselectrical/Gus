import SwiftUI

@main
struct HardlockApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    private let tick = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .onReceive(tick) { _ in model.sync() }
                .onChange(of: scenePhase) { phase in
                    if phase == .active { model.sync() }
                }
        }
    }
}
