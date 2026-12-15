import Foundation
import SwiftUI
import Testing
@testable import Starter

@MainActor
@Suite("Settings")
struct SettingsTests {
    private func defaults() -> UserDefaults {
        let name = "starter-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func appearanceStartsAtSystemAndIsKept() {
        let store = defaults()
        let settings = AppSettings(defaults: store)
        #expect(settings.appearance == .system)
        settings.appearance = .dark
        #expect(store.string(forKey: AppSettings.appearanceKey) == "dark")
        #expect(AppSettings(defaults: store).appearance == .dark)
    }

    @Test func anUnknownStoredAppearanceFallsBackToSystem() {
        let store = defaults()
        store.set("sepia", forKey: AppSettings.appearanceKey)
        #expect(AppSettings(defaults: store).appearance == .system)
    }

    @Test func eachAppearanceMapsToAColorScheme() {
        #expect(AppSettings.Appearance.system.colorScheme == nil)
        #expect(AppSettings.Appearance.light.colorScheme == .light)
        #expect(AppSettings.Appearance.dark.colorScheme == .dark)
        #expect(AppSettings.Appearance.allCases.map(\.id) == ["system", "light", "dark"])
        #expect(AppSettings.Appearance.allCases.map { String(localized: $0.title) } == ["System", "Light", "Dark"])
    }

    @Test func aboutReadsVersionBuildAndStage() {
        let about = AboutInfo(infoDictionary: ["CFBundleShortVersionString": "1.4.2", "CFBundleVersion": "57", "AppStage": "development"])
        #expect(about == AboutInfo(infoDictionary: ["CFBundleShortVersionString": "1.4.2", "CFBundleVersion": "57", "AppStage": "development"]))
        #expect([about.version, about.build, about.stageTitle] == ["1.4.2", "57", "Development"])
        #expect(about.stage == .development)
        let missing = AboutInfo(infoDictionary: [:])
        #expect([missing.version, missing.build, missing.stageTitle] == ["–", "–", "–"])
    }

    @Test func theBuiltAppKnowsItsStage() {
        #expect(AboutInfo(infoDictionary: Bundle.main.infoDictionary ?? [:]).stage == .local)
    }

    @Test func anUnknownStageShowsADash() {
        #expect(AboutInfo(infoDictionary: ["AppStage": "staging"]).stage == nil)
        #expect(AboutInfo(infoDictionary: ["AppStage": "staging"]).stageTitle == "–")
    }

    @Test func everyStageHasATranslatedTitle() {
        #expect(AppConfig.Stage.allCases.map { String(localized: $0.title) } == ["Local", "Development", "Production"])
    }

    @Test func onlyProductionHidesTheTestCrash() {
        #expect(AboutInfo(infoDictionary: ["AppStage": "local"]).offersTestCrash)
        #expect(AboutInfo(infoDictionary: ["AppStage": "development"]).offersTestCrash)
        #expect(!AboutInfo(infoDictionary: ["AppStage": "production"]).offersTestCrash)
    }
}
