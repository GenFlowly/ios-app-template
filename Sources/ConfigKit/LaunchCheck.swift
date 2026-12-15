import Foundation
import OSLog

/// What the launch check does when a config value is bad.
public enum LaunchCheck: Sendable, Equatable {
    /// Stops the app with a message naming every bad key, so the developer fixes the stage before anything else.
    case failLoudly
    /// Logs one fault per bad key and carries on, so a shipped build never crashes on its config.
    case logFault

    /// `failLoudly` in a Debug build and `logFault` in a Release build.
    public static var forThisBuild: LaunchCheck {
        #if DEBUG
        .failLoudly
        #else
        .logFault
        #endif
    }
}

public extension ConfigReader {
    /// Checks every key the app reads, first thing at launch. In a Debug build a bad value stops the app with a
    /// message naming every bad key; in a Release build each is logged as a fault. Returns the problems, so the app
    /// can report them once its observability has started.
    @discardableResult
    func checkAtLaunch(_ keys: [any AnyConfigKey], mode: LaunchCheck = .forThisBuild) -> [ConfigError] {
        let subsystem = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        return checkAtLaunch(keys, mode: mode, logger: Logger(subsystem: subsystem, category: "config")) { fatalError($0) }
    }

    internal func checkAtLaunch(
        _ keys: [any AnyConfigKey],
        mode: LaunchCheck,
        logger: Logger,
        stop: (String) -> Void
    ) -> [ConfigError] {
        let problems = problems(keys)
        guard !problems.isEmpty else { return [] }
        switch mode {
        case .failLoudly:
            stop(Self.failureMessage(problems))
        case .logFault:
            for problem in problems {
                logger.fault("config: \(problem.summary, privacy: .public)")
            }
        }
        return problems
    }

    internal static func failureMessage(_ problems: [ConfigError]) -> String {
        let count = problems.count == 1 ? "1 config value is" : "\(problems.count) config values are"
        let lines = problems.map { "  • \($0.description)" }
        return "\(count) bad. Fix the stage's xcconfig:\n" + lines.joined(separator: "\n")
    }
}
