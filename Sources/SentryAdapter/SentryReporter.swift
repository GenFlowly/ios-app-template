import Foundation
import ObservabilityKit
import os
import Sentry

/// The Sentry-backed `ErrorReporter`: handled errors, messages, `AppLog` lines and spans go to Sentry, and the SDK
/// adds crashes, app hangs, failed requests to the app's own servers and sessions. Only `start(_:)` makes one, and
/// only when the app has a DSN; without one the app keeps the OSLog reporter.
public final class SentryReporter: ErrorReporter {
    private let minimumLogLevel: LogLevel

    private init(minimumLogLevel: LogLevel) {
        self.minimumLogLevel = minimumLogLevel
    }

    /// Starts Sentry and returns the reporter to install, or nil when `settings` has no DSN, Sentry can't parse it, or
    /// Sentry didn't start. Usually called through `AppObservability.start(sentry:)`.
    @MainActor
    public static func start(_ settings: SentrySettings) -> SentryReporter? {
        start(settings, adjust: { _ in })
    }

    @MainActor
    static func start(_ settings: SentrySettings, adjust: (Options) -> Void) -> SentryReporter? {
        guard let options = options(for: settings) else { return nil }
        adjust(options)
        SentrySDK.start(options: options)
        guard SentrySDK.isEnabled else { return nil }
        return SentryReporter(minimumLogLevel: settings.minimumLogLevel)
    }

    /// The SDK options for `settings`, or nil when there's no DSN or Sentry can't parse it.
    static func options(for settings: SentrySettings) -> Options? {
        guard let dsn = settings.usableDSN else { return nil }
        let options = Options()
        options.dsn = dsn
        guard options.parsedDsn != nil else { return nil }
        options.environment = settings.environment
        options.releaseName = settings.releaseName
        options.sendDefaultPii = false
        options.enableCrashHandler = true
        options.enableAppHangTracking = true
        options.enableAutoSessionTracking = true
        options.enableLogs = true
        options.tracesSampleRate = NSNumber(value: min(max(settings.tracesSampleRate, 0), 1))
        options.failedRequestTargets = SentryFailedRequests.targets(settings.apiHosts)
        options.tracePropagationTargets = SentryFailedRequests.targets(settings.apiHosts)
        options.beforeBreadcrumb = SentryScrubbing.breadcrumb
        options.beforeSendSpan = SentryScrubbing.span
        options.beforeSendLog = SentryScrubbing.log
        options.beforeSend = SentryAppHangFilter.beforeSend
        return options
    }

    public func capture(_ error: any Error, context: [String: String]) {
        SentrySDK.capture(error: error) { scope in
            for (key, value) in context { scope.setTag(value: value, key: key) }
        }
    }

    public func captureMessage(_ message: String) {
        SentrySDK.capture(message: message)
    }

    public func log(_ entry: LogEntry) {
        guard entry.level >= minimumLogLevel else { return }
        var attributes: [String: Any] = entry.attributes
        attributes["category"] = entry.category
        let logger = SentrySDK.logger
        switch entry.level {
        case .debug: logger.debug(entry.message, attributes: attributes)
        case .info, .notice: logger.info(entry.message, attributes: attributes)
        case .warning: logger.warn(entry.message, attributes: attributes)
        case .error: logger.error(entry.message, attributes: attributes)
        case .fault: logger.fatal(entry.message, attributes: attributes)
        }
    }

    public func startSpan(name: String, operation: String) -> any TimingSpan {
        SentryTimingSpan(SentrySDK.startTransaction(name: name, operation: operation))
    }

    /// Crashes the app on purpose, so a build's crash reporting and symbolication can be checked in Sentry. For a
    /// Settings row that production builds never show.
    @MainActor
    public static func sendTestCrash() {
        SentrySDK.crash()
    }
}

/// A `TimingSpan` over a Sentry transaction or child span. Sentry's spans lock their own state, so one can be
/// shared across threads.
final class SentryTimingSpan: TimingSpan, @unchecked Sendable {
    let span: any Span
    private let marks = OSAllocatedUnfairLock(initialState: Set<String>())

    init(_ span: any Span) {
        self.span = span
    }

    func startChild(name: String, operation: String) -> any TimingSpan {
        SentryTimingSpan(span.startChild(operation: operation, description: name))
    }

    func mark(_ operation: String) {
        guard marks.withLock({ $0.insert(operation).inserted }) else { return }
        let child = span.startChild(operation: operation, description: operation)
        child.startTimestamp = span.startTimestamp
        child.finish()
    }

    func setData(_ value: String, key: String) {
        span.setData(value: value, key: key)
    }

    func finish(error: (any Error)?) {
        span.finish(status: error == nil ? .ok : .internalError)
    }
}

public extension AppObservability {
    /// Starts Sentry with `settings` and installs its reporter, or keeps the OSLog reporter when there's no DSN.
    /// Call it once, first thing at launch. A second call changes nothing, and doesn't restart Sentry.
    @MainActor
    static func start(sentry settings: SentrySettings, ignoring: @escaping @Sendable (any Error) -> Bool = isCancellation) {
        guard !isStarted else {
            start(reporter: nil, ignoring: ignoring)
            return
        }
        start(reporter: SentryReporter.start(settings), ignoring: ignoring)
    }
}
