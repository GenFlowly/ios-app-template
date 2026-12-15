import Foundation
import OSLog
import Testing
@testable import ConfigKit

@Suite("Launch check")
struct LaunchCheckTests {
    private static let allKeys: [any AnyConfigKey] = [Keys.name, Keys.api, Keys.analytics, Keys.dsn, Keys.stage]

    private static var good: [String: Any] { [
        "APP_DISPLAY_NAME": "Notes",
        "API_BASE_URL": "https://api.example.test",
        "ANALYTICS_ENABLED": "NO",
        "APP_STAGE": "local",
    ] }

    private static var bad: [String: Any] { [
        "APP_DISPLAY_NAME": "Notes",
        "API_BASE_URL": "REPLACE_WITH_API_BASE_URL",
        "ANALYTICS_ENABLED": "sometimes",
    ] }

    private let logger = Logger(subsystem: "tests.config", category: "config")

    @Test func goodConfigPassesQuietly() {
        var stopped: [String] = []
        let problems = ConfigReader(infoDictionary: Self.good)
            .checkAtLaunch(Self.allKeys, mode: .failLoudly, logger: logger) { stopped.append($0) }
        #expect(problems.isEmpty)
        #expect(stopped.isEmpty)
        #expect(ConfigReader(infoDictionary: Self.good).checkAtLaunch(Self.allKeys).isEmpty)
    }

    @Test func inDebugItStopsNamingEveryBadKey() throws {
        var stopped: [String] = []
        let problems = ConfigReader(infoDictionary: Self.bad)
            .checkAtLaunch(Self.allKeys, mode: .failLoudly, logger: logger) { stopped.append($0) }
        #expect(problems.map(\.key) == ["API_BASE_URL", "ANALYTICS_ENABLED", "APP_STAGE"])
        let message = try #require(stopped.first)
        #expect(stopped.count == 1)
        #expect(message.hasPrefix("3 config values are bad. Fix the stage's xcconfig:\n"))
        for key in ["API_BASE_URL", "ANALYTICS_ENABLED", "APP_STAGE"] {
            #expect(message.contains(key))
        }
        #expect(!message.contains("APP_DISPLAY_NAME"))
        #expect(!message.contains("SENTRY_DSN"))
    }

    @Test func oneBadKeyIsCountedInTheSingular() {
        let message = ConfigReader.failureMessage([.missing(key: "API_BASE_URL")])
        #expect(message == "1 config value is bad. Fix the stage's xcconfig:\n  • \(ConfigError.missing(key: "API_BASE_URL").description)")
    }

    @Test func inReleaseItLogsAFaultPerKeyAndCarriesOn() async throws {
        let subsystem = "tests.\(UUID().uuidString)"
        let since = Date()
        var stopped: [String] = []
        let problems = ConfigReader(infoDictionary: Self.bad)
            .checkAtLaunch(Self.allKeys, mode: .logFault, logger: Logger(subsystem: subsystem, category: "config")) { stopped.append($0) }
        #expect(problems.count == 3)
        #expect(stopped.isEmpty)
        var lines: [OSLogEntryLog] = []
        for _ in 0..<30 where lines.count < 3 {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let start = store.position(timeIntervalSinceEnd: since.timeIntervalSinceNow - 1)
            lines = try store.getEntries(at: start, matching: NSPredicate(format: "subsystem == %@", subsystem))
                .compactMap { $0 as? OSLogEntryLog }
            if lines.count < 3 { try await Task.sleep(for: .milliseconds(100)) }
        }
        #expect(lines.map(\.composedMessage) == problems.map { "config: \($0.summary)" })
        #expect(lines.allSatisfy { $0.level == .fault })
        #expect(!lines.contains { $0.composedMessage.contains("sometimes") })
    }

    @Test func theModeFollowsTheBuild() {
        #if DEBUG
        #expect(LaunchCheck.forThisBuild == .failLoudly)
        #else
        #expect(LaunchCheck.forThisBuild == .logFault)
        #endif
    }

    @Test func problemsListsEveryBadKeyInOrder() {
        let problems = ConfigReader(infoDictionary: Self.bad).problems(Self.allKeys)
        #expect(problems == [
            .placeholder(key: "API_BASE_URL", value: "REPLACE_WITH_API_BASE_URL"),
            .invalid(key: "ANALYTICS_ENABLED", value: "sometimes", expected: "YES or NO"),
            .missing(key: "APP_STAGE"),
        ])
    }
}
