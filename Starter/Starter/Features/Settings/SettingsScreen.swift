import ComponentKit
import DesignKit
import LocalizationKit
import SwiftUI

/// The example settings: the appearance and the language, each chosen on a screen of its own, and About with the
/// version and build (plus the stage in Debug builds), then a test crash on every stage but production.
struct SettingsScreen: View {
    /// The screens Settings opens.
    enum Page: Hashable { case appearance, language }

    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Bindable var settings: AppSettings
    let language: LanguageChoice
    let about: AboutInfo
    var sendTestCrash: @MainActor () -> Void = {}
    @State private var path: [Page] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.xl) {
                    RowGroup {
                        LinkRow(AppSettings.appearanceTitle.string(in: locale), value: settings.appearance.title.string(in: locale)) {
                            path.append(.appearance)
                        }
                        .accessibilityIdentifier("settings.appearance")
                        LinkRow(LocalizedStringResource("Language", comment: "[settings] Row that opens the list of languages the app can show its text in. The row's value is the language in use, named in itself. One word.").string(in: locale), value: language.inUse.name) {
                            path.append(.language)
                        }
                        .accessibilityIdentifier("settings.language")
                    }
                    RowGroup(LocalizedStringResource("About", comment: "[settings] Section title above the version, build and stage.").string(in: locale)) {
                        ValueRow(LocalizedStringResource("Version", comment: "[settings.about] Row label: the app's version number.").string(in: locale), value: about.version)
                            .accessibilityIdentifier("about.version")
                        ValueRow(LocalizedStringResource("Build", comment: "[settings.about] Row label: the app's build number.").string(in: locale), value: about.build)
                            .accessibilityIdentifier("about.build")
                        #if DEBUG
                        ValueRow(LocalizedStringResource("Stage", comment: "[settings.about] Row label, Debug builds only: which backend stage the build uses.").string(in: locale), value: about.stageTitle(in: locale))
                            .accessibilityIdentifier("about.stage")
                        #endif
                    }
                    if about.offersTestCrash {
                        ActionButton(LocalizedStringResource("Send test crash", comment: "[settings.testing] Button, test builds only: crashes the app on purpose so the team can check crash reports. Short.").string(in: locale), kind: .destructive, fillsWidth: true) {
                            sendTestCrash()
                        }
                        .accessibilityIdentifier("settings.testCrash")
                    }
                }
                .padding(theme.spacing.l)
            }
            .background(theme.colors.background)
            // A string rather than a Text, so the title changes when the language does while another screen is on top.
            .navigationTitle(LocalizedStringResource("Settings", comment: "[settings] Tab and title of the settings screen. One word if possible.").string(in: locale))
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .appearance: AppearanceScreen(settings: settings)
                case .language: LanguagePicker(choice: language)
                }
            }
        }
    }
}

/// The appearance choices, System, Light and Dark, with a check on the chosen one.
struct AppearanceScreen: View {
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Bindable var settings: AppSettings

    var body: some View {
        ScrollView {
            RowGroup {
                ForEach(AppSettings.Appearance.allCases) { appearance in
                    OptionRow(appearance.title.string(in: locale), isSelected: settings.appearance == appearance) {
                        settings.appearance = appearance
                    }
                    .accessibilityIdentifier("appearance.\(appearance.rawValue)")
                }
            }
            .padding(theme.spacing.l)
        }
        .background(theme.colors.background)
        .navigationTitle(AppSettings.appearanceTitle.string(in: locale))
    }
}
