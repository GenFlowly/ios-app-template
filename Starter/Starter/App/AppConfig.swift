import ConfigKit
import Foundation
import ObservabilityKit
import SentryAdapter

/// The values the app reads from its xcconfig stage, through Info.plist. A new value goes in every stage's xcconfig,
/// in BuildSettings/Info.plist, and in `all`.
enum AppConfig {
    enum Stage: String, ConfigValue, CaseIterable {
        case local, development, production

        var title: LocalizedStringResource {
            switch self {
            case .local: LocalizedStringResource("Local", comment: "[settings.about] Stage value, test builds only: the build talks to a server on this Mac.")
            case .development: LocalizedStringResource("Development", comment: "[settings.about] Stage value, test builds only: the build talks to the development servers.")
            case .production: LocalizedStringResource("Production", comment: "[settings.about] Stage value: the build talks to the live servers.")
            }
        }
    }

    static let stage = ConfigKey<Stage>("AppStage")
    static let sentryDSN = ConfigKey<String?>("SentryDSN")

    static let all: [any AnyConfigKey] = [stage, sentryDSN]

    /// Checks the config and starts observability. Called once, first thing at launch: a Debug build stops on a bad
    /// value, a Release build reports it.
    @MainActor
    static func start(_ config: ConfigReader = ConfigReader(), check: LaunchCheck = .forThisBuild) {
        let problems = config.checkAtLaunch(all, mode: check)
        AppObservability.start(sentry: sentrySettings(config))
        for problem in problems {
            AppObservability.captureMessage("config: \(problem.summary)")
        }
    }

    static func sentrySettings(_ config: ConfigReader) -> SentrySettings {
        let dsn = (try? config.value(sentryDSN)) ?? nil
        return SentrySettings(dsn: dsn, environment: (try? config.value(stage))?.rawValue ?? "unknown")
    }
}
