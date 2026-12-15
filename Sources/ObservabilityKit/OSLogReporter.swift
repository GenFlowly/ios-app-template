import Foundation
import OSLog
import os

/// The reporter every app starts with, and keeps when it has no SDK: errors and messages go to the device log,
/// and spans become signpost intervals (seen in Instruments) plus a debug line with their duration. It needs no
/// network and no account.
public struct OSLogReporter: ErrorReporter {
    private let logger: Logger
    private let signposter: OSSignposter

    /// Logs under `subsystem` (the app's bundle ID when nil) and `category`.
    public init(subsystem: String? = nil, category: String = "errors") {
        logger = Logger(subsystem: subsystem ?? DefaultSubsystem.name, category: category)
        signposter = OSSignposter(logger: logger)
    }

    public func capture(_ error: any Error, context: [String: String]) {
        logger.error("\(Self.describe(error, context: context), privacy: .public)")
    }

    public func captureMessage(_ message: String) {
        logger.notice("\(message, privacy: .public)")
    }

    public func startSpan(name: String, operation: String) -> any TimingSpan {
        SignpostSpan(name: name, operation: operation, logger: logger, signposter: signposter)
    }

    static func describe(_ error: any Error, context: [String: String]) -> String {
        "captured error: \(String(reflecting: error))" + Attributes.suffix(context)
    }
}

/// A span timed with OSSignposter, which logs its duration when it finishes.
final class SignpostSpan: TimingSpan {
    private struct State {
        var interval: OSSignpostIntervalState?
        var marks: Set<String> = []
        var data: [String: String] = [:]
    }

    private let name: String
    private let operation: String
    private let logger: Logger
    private let signposter: OSSignposter
    private let id: OSSignpostID
    private let started = ContinuousClock.now
    private let state: OSAllocatedUnfairLock<State>

    init(name: String, operation: String, logger: Logger, signposter: OSSignposter) {
        self.name = name
        self.operation = operation
        self.logger = logger
        self.signposter = signposter
        id = signposter.makeSignpostID()
        let interval = signposter.beginInterval(
            "span", id: id, "\(operation, privacy: .public) \(name, privacy: .public)"
        )
        state = OSAllocatedUnfairLock(uncheckedState: State(interval: interval))
    }

    var isFinished: Bool { state.withLock { $0.interval == nil } }

    func startChild(name: String, operation: String) -> any TimingSpan {
        SignpostSpan(name: name, operation: operation, logger: logger, signposter: signposter)
    }

    func mark(_ operation: String) {
        guard state.withLock({ $0.marks.insert(operation).inserted }) else { return }
        let elapsed = started.duration(to: .now)
        signposter.emitEvent("mark", id: id, "\(operation, privacy: .public)")
        let line = Self.summary(of: "\(self.operation) \(self.name) → \(operation)", elapsed: elapsed)
        logger.debug("\(line, privacy: .public)")
    }

    func setData(_ value: String, key: String) {
        state.withLock { $0.data[key] = value }
    }

    func finish(error: (any Error)?) {
        let finished: (interval: OSSignpostIntervalState, data: [String: String])? = state.withLock { state in
            guard let interval = state.interval else { return nil }
            state.interval = nil
            return (interval, state.data)
        }
        guard let finished else { return }
        let elapsed = started.duration(to: .now)
        signposter.endInterval("span", finished.interval, "\(error == nil ? "ok" : "failed", privacy: .public)")
        let line = Self.summary(of: "\(operation) \(name)", elapsed: elapsed, error: error, data: finished.data)
        logger.debug("\(line, privacy: .public)")
    }

    static func summary(
        of span: String,
        elapsed: Duration,
        error: (any Error)? = nil,
        data: [String: String] = [:]
    ) -> String {
        let milliseconds = Double(elapsed.components.seconds) * 1_000 + Double(elapsed.components.attoseconds) / 1e15
        let outcome = error.map { " failed: \(String(reflecting: $0))" } ?? ""
        return "\(span) took \(Int(milliseconds.rounded())) ms\(outcome)" + Attributes.suffix(data)
    }
}

/// Key-value pairs as they appear at the end of a log line: ` key=value`, sorted by key.
enum Attributes {
    static func suffix(_ attributes: [String: String]) -> String {
        attributes.sorted { $0.key < $1.key }.map { " \($0.key)=\($0.value)" }.joined()
    }
}
