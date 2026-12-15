import Foundation

/// Where the app's errors, messages, logs and timings go. `AppObservability` holds the one the app installed at
/// launch and call sites go through it, so no call site names an SDK. `OSLogReporter` is the default; an SDK
/// adapter such as `SentryReporter` is another.
public protocol ErrorReporter: Sendable {
    /// Reports a handled error, tagged with `context`.
    func capture(_ error: any Error, context: [String: String])

    /// Reports something worth a look that isn't an error.
    func captureMessage(_ message: String)

    /// Sends a line from `AppLog` on to the reporter's own log store. `AppLog` has already written it to OSLog.
    func log(_ entry: LogEntry)

    /// Starts timing one operation, such as loading a screen's data.
    func startSpan(name: String, operation: String) -> any TimingSpan
}

public extension ErrorReporter {
    func log(_ entry: LogEntry) {}

    func startSpan(name: String, operation: String) -> any TimingSpan { UntimedSpan() }
}

/// How severe a log line is, from least to most.
public enum LogLevel: Int, Sendable, Comparable, CaseIterable {
    case debug, info, notice, warning, error, fault

    public static func < (lhs: LogLevel, rhs: LogLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// One line written through `AppLog`.
public struct LogEntry: Sendable, Equatable {
    public let level: LogLevel
    public let message: String
    /// The `AppLog` category, such as "sync".
    public let category: String
    public let attributes: [String: String]

    public init(level: LogLevel, message: String, category: String, attributes: [String: String] = [:]) {
        self.level = level
        self.message = message
        self.category = category
        self.attributes = attributes
    }
}

/// One timed operation. Finish it exactly once.
public protocol TimingSpan: AnyObject, Sendable {
    /// Starts timing a step inside this operation.
    func startChild(name: String, operation: String) -> any TimingSpan

    /// Records the time from this span's start to now as a child span, such as the time to a stream's first byte.
    /// Only the first mark with a given operation counts, so it's safe to call on every chunk.
    func mark(_ operation: String)

    /// Attaches a value to the span, such as the size of the page it loaded.
    func setData(_ value: String, key: String)

    /// Ends the span, as failed when `error` isn't nil.
    func finish(error: (any Error)?)
}

/// A span that records nothing, for reporters that don't time.
public final class UntimedSpan: TimingSpan {
    public init() {}

    public func startChild(name: String, operation: String) -> any TimingSpan { UntimedSpan() }
    public func mark(_ operation: String) {}
    public func setData(_ value: String, key: String) {}
    public func finish(error: (any Error)?) {}
}

/// The OSLog subsystem the package logs under when the app doesn't name one: the app's bundle ID.
enum DefaultSubsystem {
    static var name: String { Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName }
}
