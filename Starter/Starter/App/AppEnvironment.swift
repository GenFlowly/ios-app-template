import ConfigKit
import Foundation
import Observation
import SentryAdapter

/// The one place services are built. Views get what they need from it through the SwiftUI environment, so a test or
/// preview can hand them a different store or settings.
@MainActor
@Observable
final class AppEnvironment {
    let items: ItemsViewModel
    let settings: AppSettings
    let about: AboutInfo
    let sendTestCrash: @MainActor () -> Void

    init(items: ItemsViewModel, settings: AppSettings, about: AboutInfo, sendTestCrash: @escaping @MainActor () -> Void = SentryReporter.sendTestCrash) {
        self.items = items
        self.settings = settings
        self.about = about
        self.sendTestCrash = sendTestCrash
    }

    /// The app as launched: seeded the way the launch arguments ask, settings in the app's defaults or a test's suite.
    static func live(options: LaunchOptions = LaunchOptions(), bundle: Bundle = .main) -> AppEnvironment {
        let defaults = options.defaultsSuite.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        if options.resetSettings, let suite = options.defaultsSuite {
            defaults.removePersistentDomain(forName: suite)
        }
        let store = InMemoryItemStore(items: options.seed == .sample ? Item.samples : [])
        return AppEnvironment(
            items: ItemsViewModel(store: store),
            settings: AppSettings(defaults: defaults),
            about: AboutInfo(infoDictionary: bundle.infoDictionary ?? [:])
        )
    }
}
