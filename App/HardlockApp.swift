import Combine
import SwiftUI

@main
struct HardlockApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    private let timer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .task { await model.start() }
                .onReceive(timer) { _ in model.tick() }
                .onChange(of: scenePhase) { phase in
                    if phase == .active { model.sync() }
                }
        }
    }
}
