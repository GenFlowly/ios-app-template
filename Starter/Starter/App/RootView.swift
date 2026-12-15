import DesignKit
import SwiftUI

/// The app's two tabs, in the appearance and the language the person picked in Settings.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        TabView {
            Tab {
                ItemsScreen(model: environment.items)
            } label: {
                Label { Text("Items", comment: "[items] Tab and title of the list of items. One or two words.") } icon: { Image(systemName: "list.bullet") }
            }
            Tab {
                SettingsScreen(settings: environment.settings, language: environment.language, about: environment.about, sendTestCrash: environment.sendTestCrash)
            } label: {
                Label { Text("Settings", comment: "[settings] Tab and title of the settings screen. One word if possible.") } icon: { Image(systemName: "gear") }
            }
        }
        .preferredColorScheme(environment.settings.appearance.colorScheme)
        .environment(\.locale, environment.language.locale)
        .environment(\.layoutDirection, environment.language.layoutDirection)
    }
}
