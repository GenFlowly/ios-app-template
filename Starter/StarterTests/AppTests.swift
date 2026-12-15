import ConfigKit
import DesignKit
import Foundation
import SwiftUI
import TestKit
import Testing
@testable import Starter

@MainActor
@Suite("App")
struct AppTests {
    @Test func theAppsThemePassesTheThemeCheck() {
        let problems = ThemeChecks.problems(for: .app)
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func launchOptionsReadSeedDefaultsAndReset() {
        let options = LaunchOptions(arguments: ["Starter", "-starterSeed", "empty", "-starterDefaults", "suite", "-starterReset", "-starterNow", "2026-03-01T09:00:00Z"])
        #expect(options.seed == .empty)
        #expect(options.defaultsSuite == "suite")
        #expect(options.resetSettings)
        #expect(options.now == Date(timeIntervalSince1970: 1_772_355_600))
        let plain = LaunchOptions(arguments: ["Starter", "-starterSeed", "lots", "-starterDefaults"])
        #expect(plain.seed == .sample)
        #expect(plain.defaultsSuite == nil)
        #expect(!plain.resetSettings)
        #expect(plain.now == nil)
        #expect(LaunchOptions(arguments: ["-starterNow", "yesterday"]).now == nil)
    }

    @Test func theLiveEnvironmentFollowsTheLaunchOptions() {
        let suite = "starter-tests-\(UUID().uuidString)"
        UserDefaults(suiteName: suite)!.set("dark", forKey: AppSettings.appearanceKey)
        let empty = AppEnvironment.live(options: LaunchOptions(arguments: ["-starterSeed", "empty", "-starterDefaults", suite, "-starterReset"]))
        #expect(empty.items.isEmpty)
        #expect(empty.settings.appearance == .system)
        let seeded = AppEnvironment.live(options: LaunchOptions(arguments: ["-starterNow", "2026-03-01T09:00:00Z"]))
        #expect(seeded.items.items == Item.samples(now: Date(timeIntervalSince1970: 1_772_355_600)))
        #expect(seeded.items.add(title: "Fixed").added == Date(timeIntervalSince1970: 1_772_355_600))
        #expect(seeded.about.stage == .local)
    }

    /// The language is kept with the other settings: in a test's suite when it has one, which a reset clears.
    @Test func theLanguageChoiceLivesWithTheSettings() {
        let suite = "starter-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        AppEnvironment.live(options: LaunchOptions(arguments: ["-starterDefaults", suite])).language.code = "fr"
        #expect(defaults.stringArray(forKey: "AppleLanguages") == ["fr"])
        #expect(AppEnvironment.live(options: LaunchOptions(arguments: ["-starterDefaults", suite])).language.code == "fr")
        #expect(AppEnvironment.live(options: LaunchOptions(arguments: ["-starterDefaults", suite, "-starterReset"])).language.code == nil)
    }

    @Test func sentryGetsTheDSNAndStageFromConfig() {
        let settings = AppConfig.sentrySettings(ConfigReader(infoDictionary: ["AppStage": "development", "SentryDSN": "https://key@example.invalid/1"]))
        #expect(settings.dsn == "https://key@example.invalid/1")
        #expect(settings.environment == "development")
        let local = AppConfig.sentrySettings(ConfigReader(infoDictionary: ["AppStage": "local", "SentryDSN": ""]))
        #expect(local.dsn == nil)
        #expect(AppConfig.sentrySettings(ConfigReader(infoDictionary: [:])).environment == "unknown")
    }

    @Test func theBuiltAppsConfigIsComplete() {
        #expect(ConfigReader().problems(AppConfig.all).isEmpty)
        #expect(!ConfigReader(infoDictionary: ["AppStage": "staging"]).problems(AppConfig.all).isEmpty)
    }

    @Test func aBadConfigInAReleaseBuildIsReportedNotFatal() {
        AppConfig.start(ConfigReader(infoDictionary: ["AppStage": "$(APP_STAGE)"]), check: .logFault)
    }

    @Test func everyScreenRenders() {
        for seed in [LaunchOptions.Seed.sample, .empty] {
            let environment = AppEnvironment.live(options: LaunchOptions(arguments: ["-starterSeed", seed.rawValue]))
            for view in [
                AnyView(RootView().environment(environment)),
                AnyView(ItemsScreen(model: environment.items)),
                AnyView(SettingsScreen(settings: environment.settings, language: environment.language, about: environment.about, sendTestCrash: environment.sendTestCrash)),
                AnyView(NavigationStack { AppearanceScreen(settings: environment.settings) }),
                AnyView(ItemDetailScreen(item: Item.samples(now: .now)[0])),
                AnyView(ItemDetailScreen(item: Item(title: "No note", added: .now))),
            ] {
                let renderer = ImageRenderer(content: view.theme(.app).frame(width: 402, height: 874))
                #expect(renderer.uiImage != nil)
            }
        }
    }
}
