import Foundation
import OSLog

/// The app's logger. Every line goes to OSLog, under the app's subsystem and this log's category. When the installed
/// reporter keeps logs of its own, as `SentryReporter` does, the line goes there too.
///
/// Lines can leave the device, so they're written as public: never put personal data, tokens or request bodies in a
/// message or an attribute.
///
/// ```swift
/// let log = AppLog(category: "sync")
/// log.info("Synced the inbox", attributes: ["count": "\(items.count)"])
/// ```
public struct AppLog: Sendable {
    public let category: String
    private let logger: Logger
    private let reporter: @Sendable () -> any ErrorReporter

    /// Logs under `category` and `subsystem` (the app's bundle ID when nil).
    public init(category: String, subsystem: String? = nil) {
        self.init(category: category, subsystem: subsystem, reporter: { AppObservability.reporter })
    }

    init(category: String, subsystem: String?, reporter: @escaping @Sendable () -> any ErrorReporter) {
        self.category = category
        logger = Logger(subsystem: subsystem ?? DefaultSubsystem.name, category: category)
        self.reporter = reporter
    }

    public func debug(_ message: String, attributes: [String: String] = [:]) { log(.debug, message, attributes: attributes) }
    public func info(_ message: String, attributes: [String: String] = [:]) { log(.info, message, attributes: attributes) }
    public func notice(_ message: String, attributes: [String: String] = [:]) { log(.notice, message, attributes: attributes) }
    public func warning(_ message: String, attributes: [String: String] = [:]) { log(.warning, message, attributes: attributes) }
    public func error(_ message: String, attributes: [String: String] = [:]) { log(.error, message, attributes: attributes) }
    public func fault(_ message: String, attributes: [String: String] = [:]) { log(.fault, message, attributes: attributes) }

    public func log(_ level: LogLevel, _ message: String, attributes: [String: String] = [:]) {
        let line = message + Attributes.suffix(attributes)
        switch level {
        case .debug: logger.debug("\(line, privacy: .public)")
        case .info: logger.info("\(line, privacy: .public)")
        case .notice: logger.notice("\(line, privacy: .public)")
        case .warning: logger.warning("\(line, privacy: .public)")
        case .error: logger.error("\(line, privacy: .public)")
        case .fault: logger.fault("\(line, privacy: .public)")
        }
        reporter().log(LogEntry(level: level, message: message, category: category, attributes: attributes))
    }
}
