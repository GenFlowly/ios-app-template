import DesignKit
import SwiftUI

/// The example settings: the appearance, and the version and build in About (plus the stage in Debug builds, and a
/// test crash on every stage but production).
struct SettingsScreen: View {
    @Environment(\.theme) private var theme
    @Bindable var settings: AppSettings
    let about: AboutInfo
    var sendTestCrash: @MainActor () -> Void = {}

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $settings.appearance) {
                        ForEach(AppSettings.Appearance.allCases) { appearance in
                            Text(appearance.title).tag(appearance)
                        }
                    } label: {
                        Text("Appearance", comment: "[settings] Label of the picker that chooses light, dark or the system's appearance.")
                    }
                    .accessibilityIdentifier("settings.appearance")
                }
                .listRowBackground(theme.colors.surface)
                Section {
                    row(Text("Version", comment: "[settings.about] Row label: the app's version number."), value: about.version, id: "about.version")
                    row(Text("Build", comment: "[settings.about] Row label: the app's build number."), value: about.build, id: "about.build")
                    #if DEBUG
                    row(Text("Stage", comment: "[settings.about] Row label, Debug builds only: which backend stage the build uses."), value: about.stageTitle, id: "about.stage")
                    #endif
                } header: {
                    Text("About", comment: "[settings] Section title above the version, build and stage.")
                }
                .listRowBackground(theme.colors.surface)
                if about.offersTestCrash {
                    Section {
                        Button(role: .destructive, action: sendTestCrash) {
                            HStack {
                                Text("Send test crash", comment: "[settings.testing] Button, test builds only: crashes the app on purpose so the team can check crash reports. Short.")
                                    .foregroundStyle(theme.colors.danger)
                                Spacer(minLength: 0)
                            }
                            .themeFont(.body)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings.testCrash")
                    }
                    .listRowBackground(theme.colors.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.colors.background)
            .foregroundStyle(theme.colors.textPrimary)
            .navigationTitle(Text("Settings", comment: "[settings] Tab and title of the settings screen. One word if possible."))
        }
    }

    private func row(_ label: Text, value: String, id: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.m) {
            label
                .foregroundStyle(theme.colors.textPrimary)
            Spacer(minLength: theme.spacing.m)
            Text(verbatim: value)
                .foregroundStyle(theme.colors.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .themeFont(.body)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(id)
    }
}
