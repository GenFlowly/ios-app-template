import Foundation
import Testing
@testable import ConfigKit

enum Stage: String, ConfigValue, CaseIterable {
    case local, development, production
}

enum Region: String, ConfigValue {
    case eu, us
}

enum Keys {
    static let name = ConfigKey<String>("APP_DISPLAY_NAME")
    static let api = ConfigKey<URL>("API_BASE_URL")
    static let analytics = ConfigKey<Bool>("ANALYTICS_ENABLED")
    static let pageSize = ConfigKey<Int>("PAGE_SIZE")
    static let dsn = ConfigKey<String?>("SENTRY_DSN")
    static let supportURL = ConfigKey<URL?>("SUPPORT_URL")
    static let stage = ConfigKey<Stage>("APP_STAGE")
    static let region = ConfigKey<Region>("REGION")
}

@Suite("Reading each type")
struct ReadingTests {
    @Test func aStringIsTrimmed() throws {
        let reader = ConfigReader(infoDictionary: ["APP_DISPLAY_NAME": "  Notes \n"])
        #expect(try reader.value(Keys.name) == "Notes")
    }

    @Test func aURLNeedsASchemeAndAHost() throws {
        let reader = ConfigReader(infoDictionary: ["API_BASE_URL": "https://api.example.test/v1"])
        #expect(try reader.value(Keys.api) == URL(string: "https://api.example.test/v1"))
        let local = ConfigReader(infoDictionary: ["API_BASE_URL": "http://localhost:8080"])
        #expect(try local.value(Keys.api).port == 8080)
    }

    @Test func aURLCutByAnXcconfigCommentIsInvalid() {
        let reader = ConfigReader(infoDictionary: ["API_BASE_URL": "https:"])
        #expect(throws: ConfigError.invalid(key: "API_BASE_URL", value: "https:", expected: "a URL with a scheme and a host")) {
            try reader.value(Keys.api)
        }
    }

    @Test func aURLWithoutASchemeIsInvalid() {
        for value in ["localhost:8080", "api.example.test/v1", "not a url"] {
            let reader = ConfigReader(infoDictionary: ["API_BASE_URL": value])
            #expect(throws: ConfigError.invalid(key: "API_BASE_URL", value: value, expected: URL.expected)) {
                try reader.value(Keys.api)
            }
        }
    }

    @Test func aBoolReadsYesNoTrueFalseAndDigits() throws {
        for (text, expected) in [("YES", true), ("yes", true), ("true", true), ("1", true), ("NO", false), ("False", false), ("0", false)] {
            #expect(try ConfigReader(infoDictionary: ["ANALYTICS_ENABLED": text]).value(Keys.analytics) == expected, "\(text)")
        }
    }

    @Test func aPlistBooleanReadsAsABool() throws {
        #expect(try ConfigReader(infoDictionary: ["ANALYTICS_ENABLED": true]).value(Keys.analytics))
        #expect(try ConfigReader(infoDictionary: ["ANALYTICS_ENABLED": false]).value(Keys.analytics) == false)
        #expect(try ConfigReader(infoDictionary: ["ANALYTICS_ENABLED": true]).value(ConfigKey<String>("ANALYTICS_ENABLED")) == "YES")
    }

    @Test func anythingElseIsNotABool() {
        let reader = ConfigReader(infoDictionary: ["ANALYTICS_ENABLED": "maybe"])
        #expect(throws: ConfigError.invalid(key: "ANALYTICS_ENABLED", value: "maybe", expected: "YES or NO")) {
            try reader.value(Keys.analytics)
        }
    }

    @Test func anIntReadsFromTextOrAPlistNumber() throws {
        #expect(try ConfigReader(infoDictionary: ["PAGE_SIZE": " 50 "]).value(Keys.pageSize) == 50)
        #expect(try ConfigReader(infoDictionary: ["PAGE_SIZE": -3]).value(Keys.pageSize) == -3)
        #expect(throws: ConfigError.invalid(key: "PAGE_SIZE", value: "fifty", expected: "a whole number")) {
            try ConfigReader(infoDictionary: ["PAGE_SIZE": "fifty"]).value(Keys.pageSize)
        }
    }

    @Test func anEnumReadsFromItsRawValue() throws {
        #expect(try ConfigReader(infoDictionary: ["APP_STAGE": "development"]).value(Keys.stage) == .development)
        #expect(throws: ConfigError.invalid(key: "APP_STAGE", value: "staging", expected: "one of local, development, production")) {
            try ConfigReader(infoDictionary: ["APP_STAGE": "staging"]).value(Keys.stage)
        }
        #expect(try ConfigReader(infoDictionary: ["REGION": "eu"]).value(Keys.region) == .eu)
        #expect(throws: ConfigError.invalid(key: "REGION", value: "apac", expected: "a Region")) {
            try ConfigReader(infoDictionary: ["REGION": "apac"]).value(Keys.region)
        }
    }

    @Test func aValueThatIsNotTextOrANumberIsInvalid() {
        let reader = ConfigReader(infoDictionary: ["APP_DISPLAY_NAME": ["Notes"]])
        #expect(throws: ConfigError.self) { try reader.value(Keys.name) }
        let error = Keys.name.problem(in: reader)
        guard case .invalid(let key, _, let expected) = error else {
            Issue.record("expected an invalid value, got \(String(describing: error))")
            return
        }
        #expect(key == "APP_DISPLAY_NAME")
        #expect(expected == "text")
    }

    @Test func theMainBundleIsTheDefault() {
        let reader = ConfigReader()
        let bundleID = ConfigKey<String>("CFBundleIdentifier")
        #expect((try? reader.value(bundleID)) == Bundle.main.bundleIdentifier)
    }
}

@Suite("Missing and placeholder values")
struct AbsentValueTests {
    @Test func aRequiredKeyThatIsNotThereIsMissing() {
        let reader = ConfigReader(infoDictionary: [:])
        #expect(throws: ConfigError.missing(key: "API_BASE_URL")) { try reader.value(Keys.api) }
        #expect(throws: ConfigError.missing(key: "APP_STAGE")) { try reader.value(Keys.stage) }
    }

    @Test func emptyIsAPlaceholderNotMissing() {
        let reader = ConfigReader(infoDictionary: ["API_BASE_URL": "  "])
        #expect(throws: ConfigError.placeholder(key: "API_BASE_URL", value: "")) { try reader.value(Keys.api) }
    }

    @Test func replaceWithIsAPlaceholder() {
        let reader = ConfigReader(infoDictionary: ["API_BASE_URL": "REPLACE_WITH_API_BASE_URL", "APP_DISPLAY_NAME": "https://REPLACE_WITH_HOST/v1"])
        #expect(throws: ConfigError.placeholder(key: "API_BASE_URL", value: "REPLACE_WITH_API_BASE_URL")) { try reader.value(Keys.api) }
        #expect(throws: ConfigError.placeholder(key: "APP_DISPLAY_NAME", value: "https://REPLACE_WITH_HOST/v1")) { try reader.value(Keys.name) }
    }

    @Test func anUnexpandedBuildSettingIsAPlaceholder() {
        for value in ["$(API_BASE_URL)", "https:/$()/api.example.test", "${API_BASE_URL}"] {
            let reader = ConfigReader(infoDictionary: ["API_BASE_URL": value])
            #expect(throws: ConfigError.placeholder(key: "API_BASE_URL", value: value)) { try reader.value(Keys.api) }
        }
    }

    @Test func anOptionalValueReadsAsNilWhenMissingOrAPlaceholder() throws {
        #expect(try ConfigReader(infoDictionary: [:]).value(Keys.dsn) == nil)
        #expect(try ConfigReader(infoDictionary: ["SENTRY_DSN": ""]).value(Keys.dsn) == nil)
        #expect(try ConfigReader(infoDictionary: ["SENTRY_DSN": "REPLACE_WITH_SENTRY_DSN"]).value(Keys.dsn) == nil)
        #expect(try ConfigReader(infoDictionary: ["SENTRY_DSN": "$(SENTRY_DSN)"]).value(Keys.dsn) == nil)
        #expect(try ConfigReader(infoDictionary: ["SENTRY_DSN": "https://key@o1.ingest.example.test/2"]).value(Keys.dsn) == "https://key@o1.ingest.example.test/2")
    }

    @Test func anOptionalValueThatIsThereMustStillBeValid() throws {
        #expect(try ConfigReader(infoDictionary: ["SUPPORT_URL": "https://example.test/support"]).value(Keys.supportURL) == URL(string: "https://example.test/support"))
        #expect(throws: ConfigError.invalid(key: "SUPPORT_URL", value: "support", expected: "a URL with a scheme and a host")) {
            try ConfigReader(infoDictionary: ["SUPPORT_URL": "support"]).value(Keys.supportURL)
        }
    }
}

@Suite("Keys and errors")
struct KeyAndErrorTests {
    @Test func aKeyIsItsName() {
        #expect(Keys.api.name == "API_BASE_URL")
        #expect(Keys.api.description == "API_BASE_URL")
        #expect(ConfigKey<URL>("API_BASE_URL") == Keys.api)
        #expect(Set([Keys.api, ConfigKey<URL>("API_BASE_URL")]).count == 1)
    }

    @Test func aGoodKeyHasNoProblem() {
        #expect(Keys.api.problem(in: ConfigReader(infoDictionary: ["API_BASE_URL": "https://api.example.test"])) == nil)
    }

    @Test func eachErrorNamesItsKey() {
        #expect(ConfigError.missing(key: "A").key == "A")
        #expect(ConfigError.placeholder(key: "B", value: "").key == "B")
        #expect(ConfigError.invalid(key: "C", value: "x", expected: "a whole number").key == "C")
    }

    @Test func theSummaryLeavesTheValueOut() {
        #expect(ConfigError.missing(key: "API_BASE_URL").summary == "API_BASE_URL is missing from Info.plist")
        #expect(ConfigError.placeholder(key: "API_BASE_URL", value: "REPLACE_WITH_X").summary == "API_BASE_URL is still a placeholder")
        #expect(ConfigError.invalid(key: "PAGE_SIZE", value: "secret-ish", expected: "a whole number").summary == "PAGE_SIZE isn't a whole number")
    }

    @Test func theDescriptionSaysHowToFixIt() {
        #expect(ConfigError.missing(key: "API_BASE_URL").description
            == "API_BASE_URL is missing from Info.plist: add it to the stage's xcconfig and to Info.plist as $(API_BASE_URL)")
        #expect(ConfigError.placeholder(key: "API_BASE_URL", value: "").description == "API_BASE_URL is still a placeholder: it's empty")
        #expect(ConfigError.placeholder(key: "API_BASE_URL", value: "REPLACE_WITH_X").description
            == "API_BASE_URL is still a placeholder: \"REPLACE_WITH_X\"")
        #expect(ConfigError.invalid(key: "PAGE_SIZE", value: "fifty", expected: "a whole number").description
            == "PAGE_SIZE isn't a whole number: \"fifty\"")
    }

    @Test func placeholdersAreRecognised() {
        #expect(Placeholder.matches(""))
        #expect(Placeholder.matches("REPLACE_WITH_DSN"))
        #expect(Placeholder.matches("$(DSN)"))
        #expect(Placeholder.matches("${DSN}"))
        #expect(!Placeholder.matches("https://api.example.test"))
        #expect(!Placeholder.matches("$5 plan"))
    }
}
