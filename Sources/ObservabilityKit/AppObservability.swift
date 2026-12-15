import Foundation
import OSLog
import os

/// The app's one entry point for errors, messages and timing. The app installs its reporter once, at launch, with
/// `start(reporter:ignoring:)`. Until then, and for good when it installs none, everything goes to OSLog.
///
/// ```swift
/// AppObservability.capture(error, context: ["screen": "inbox"])
/// let page = try await AppObservability.measure("inbox", operation: "load") { span in try await api.inbox() }
/// ```
public enum AppObservability {
    struct State: Sendable {
        var reporter: any ErrorReporter = OSLogReporter()
        var ignoring: @Sendable (any Error) -> Bool = AppObservability.isCancellation
        var isStarted = false
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())
    private static let logger = Logger(subsystem: DefaultSubsystem.name, category: "observability")

    /// The installed reporter: the OSLog reporter until `start` installs another.
    public static var reporter: any ErrorReporter { state.withLock { $0.reporter } }

    /// Whether `start` has run.
    public static var isStarted: Bool { state.withLock { $0.isStarted } }

    /// Installs `reporter` for the rest of the app's run; nil keeps the OSLog reporter. Errors `ignoring` matches
    /// aren't faults and are never reported. Call it once, first thing at launch; later calls change nothing.
    public static func start(
        reporter: (any ErrorReporter)?,
        ignoring: @escaping @Sendable (any Error) -> Bool = isCancellation
    ) {
        let installed: (any ErrorReporter)? = state.withLock { state in
            guard !state.isStarted else { return nil }
            state.isStarted = true
            if let reporter { state.reporter = reporter }
            state.ignoring = ignoring
            return state.reporter
        }
        guard let installed else {
            logger.fault("AppObservability.start ran twice; the first reporter stays")
            return
        }
        logger.notice("observability started with \(String(describing: type(of: installed)), privacy: .public)")
    }

    /// Reports a handled error, tagged with `context`, unless it's one the app said to ignore.
    public static func capture(_ error: any Error, context: [String: String] = [:]) {
        let (reporter, ignoring) = state.withLock { ($0.reporter, $0.ignoring) }
        guard !ignoring(error) else { return }
        reporter.capture(error, context: context)
    }

    /// Reports something worth a look that isn't an error.
    public static func captureMessage(_ message: String) {
        reporter.captureMessage(message)
    }

    /// Starts timing one operation. Prefer `measure`, which can't forget to finish it.
    public static func startSpan(name: String, operation: String) -> any TimingSpan {
        reporter.startSpan(name: name, operation: operation)
    }

    /// Runs `body` as one timed operation. A `body` that throws finishes the span as failed and rethrows.
    public static func measure<T>(
        _ name: String,
        operation: String,
        _ body: (any TimingSpan) throws -> T
    ) rethrows -> T {
        let span = startSpan(name: name, operation: operation)
        do {
            let result = try body(span)
            span.finish(error: nil)
            return result
        } catch {
            span.finish(error: error)
            throw error
        }
    }

    /// Runs `body` as one timed operation. A `body` that throws, or is cancelled, finishes the span as failed and
    /// rethrows.
    public static func measure<T>(
        _ name: String,
        operation: String,
        isolation: isolated (any Actor)? = #isolation,
        _ body: (any TimingSpan) async throws -> T
    ) async rethrows -> T {
        let span = startSpan(name: name, operation: operation)
        do {
            let result = try await body(span)
            span.finish(error: nil)
            return result
        } catch {
            span.finish(error: error)
            throw error
        }
    }

    /// Whether `error` only means the work was cancelled, which isn't a fault. The default for `start`'s `ignoring`;
    /// an app that ignores more errors includes it: `{ AppObservability.isCancellation($0) || isOffline($0) }`.
    public static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    static func reset() {
        state.withLock { $0 = State() }
    }
}
