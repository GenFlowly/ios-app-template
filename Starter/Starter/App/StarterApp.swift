import DesignKit
import SwiftUI

@main
struct StarterApp: App {
    @State private var environment: AppEnvironment

    init() {
        AppConfig.start()
        _environment = State(initialValue: AppEnvironment.live())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .theme(.app)
        }
    }
}
