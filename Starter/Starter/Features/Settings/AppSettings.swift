import ConfigKit
import Foundation
import LocalizationKit
import Observation
import SwiftUI

/// Settings the person chooses, kept in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        var id: String { rawValue }

        var colorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }

        var title: LocalizedStringResource {
            switch self {
            case .system: LocalizedStringResource("System", comment: "[settings.appearance] Option: follow the iPhone's light or dark setting.")
            case .light: LocalizedStringResource("Light", comment: "[settings.appearance] Option: always use the light appearance.")
            case .dark: LocalizedStringResource("Dark", comment: "[settings.appearance] Option: always use the dark appearance.")
            }
        }
    }

    /// The appearance row's title in Settings, and the title of the screen it opens.
    static let appearanceTitle = LocalizedStringResource("Appearance", comment: "[settings] Row that opens the choice of light, dark or the system's appearance, and that screen's title. One or two words.")

    static let appearanceKey = "appearance"
    private let defaults: UserDefaults

    var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: Self.appearanceKey) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        appearance = defaults.string(forKey: Self.appearanceKey).flatMap(Appearance.init(rawValue:)) ?? .system
    }
}

/// The version, build and stage, as Settings → About shows them.
struct AboutInfo: Equatable {
    let version: String
    let build: String
    let stage: AppConfig.Stage?

    init(infoDictionary: [String: Any]) {
        version = infoDictionary["CFBundleShortVersionString"] as? String ?? "–"
        build = infoDictionary["CFBundleVersion"] as? String ?? "–"
        stage = try? ConfigReader(infoDictionary: infoDictionary).value(AppConfig.stage)
    }

    /// The stage as Settings shows it: its name in `locale`'s language, or a dash.
    func stageTitle(in locale: Locale) -> String { stage.map { $0.title.string(in: locale) } ?? "–" }

    /// Every stage but production offers a test crash, so a TestFlight build can check its crash reports.
    var offersTestCrash: Bool { stage != .production }
}
