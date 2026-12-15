import Foundation
import OSLog
import Sentry
import Testing
@testable import ObservabilityKit
@testable import SentryAdapter

/// Sits after the reporter's own callbacks and keeps what they let through, then drops it, so nothing is sent.
final class Interceptor: @unchecked Sendable {
    private let lock = NSLock()
    private var _events: [Event] = []
    private var _dropped = 0
    private var _logs: [SentryLog] = []
    private var _spans: [any Span] = []
    private var _breadcrumbs: [Breadcrumb] = []

    var events: [Event] { lock.withLock { _events } }
    var dropped: Int { lock.withLock { _dropped } }
    var logs: [SentryLog] { lock.withLock { _logs } }
    var spans: [any Span] { lock.withLock { _spans } }
    var breadcrumbs: [Breadcrumb] { lock.withLock { _breadcrumbs } }

    func install(on options: Options) {
        let send = options.beforeSend
        options.beforeSend = { event in
            let kept = send?(event)
            self.lock.withLock { if let kept { self._events.append(kept) } else { self._dropped += 1 } }
            return nil
        }
        let sendLog = options.beforeSendLog
        options.beforeSendLog = { log in
            if let kept = sendLog?(log) { self.lock.withLock { self._logs.append(kept) } }
            return nil
        }
        let sendSpan = options.beforeSendSpan
        options.beforeSendSpan = { span in
            let kept = sendSpan?(span)
            if let kept { self.lock.withLock { self._spans.append(kept) } }
            return kept
        }
        let addBreadcrumb = options.beforeBreadcrumb
        options.beforeBreadcrumb = { breadcrumb in
            let kept = addBreadcrumb?(breadcrumb)
            if let kept { self.lock.withLock { self._breadcrumbs.append(kept) } }
            return kept
        }
    }

    /// Waits up to five seconds for `condition`.
    func wait(until condition: @Sendable (Interceptor) -> Bool) async throws {
        for _ in 0..<50 where !condition(self) {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}

/// Starts the real SDK, which is one per process, so these run one at a time and close it after each. The DSN's
/// host can't resolve and the interceptor drops everything, so nothing leaves the machine.
@Suite("Sentry reporter", .serialized)
@MainActor
struct SentryReporterTests {
    init() {
        SentrySDK.close()
        AppObservability.reset()
    }

    private func startSentry(
        dsn: String? = unreachableDSN,
        minimumLogLevel: LogLevel = .info
    ) throws -> (SentryReporter, Interceptor) {
        let interceptor = Interceptor()
        let settings = SentrySettings(
            dsn: dsn,
            environment: "test",
            apiHosts: [URL(string: "https://api.example.test")!],
            minimumLogLevel: minimumLogLevel,
            releaseName: "com.example.tests@1.0+1"
        )
        let reporter = try #require(SentryReporter.start(settings) { interceptor.install(on: $0) })
        return (reporter, interceptor)
    }

    @Test func withNoDSNNothingReachesSentryAndOSLogGetsTheEvent() async throws {
        var adjusted = false
        #expect(SentryReporter.start(SentrySettings(dsn: nil, environment: "local")) { _ in adjusted = true } == nil)
        #expect(SentryReporter.start(SentrySettings(dsn: "   ", environment: "local")) { _ in adjusted = true } == nil)
        #expect(!adjusted)

        AppObservability.start(sentry: SentrySettings(dsn: nil, environment: "local"))
        #expect(AppObservability.isStarted)
        #expect(AppObservability.reporter is OSLogReporter)
        #expect(!SentrySDK.isEnabled)

        let id = UUID().uuidString
        let since = Date()
        AppObservability.capture(Failure(id: id), context: ["screen": "inbox"])
        let line = try #require(try await DeviceLog.lines(containing: id, since: since).first)
        #expect(line.level == .error)
        #expect(line.composedMessage.hasSuffix(" screen=inbox"))
        #expect(!SentrySDK.isEnabled)
    }

    @Test func aDSNSentryRejectsKeepsTheOSLogReporter() {
        #expect(SentryReporter.start(SentrySettings(dsn: "not a dsn", environment: "local")) == nil)
        #expect(!SentrySDK.isEnabled)
    }

    @Test func withADSNSentryStartsAndTheReporterIsInstalled() throws {
        AppObservability.start(sentry: SentrySettings(dsn: unreachableDSN, environment: "test", releaseName: "com.example.tests@1.0+1"))
        defer { SentrySDK.close() }
        #expect(SentrySDK.isEnabled)
        let installed = try #require(AppObservability.reporter as? SentryReporter)
        AppObservability.start(sentry: SentrySettings(dsn: unreachableDSN, environment: "other"))
        #expect(AppObservability.reporter as? SentryReporter === installed)
    }

    @Test func errorsGoToSentryTaggedWithTheirContext() async throws {
        let (reporter, interceptor) = try startSentry()
        defer { SentrySDK.close() }
        reporter.capture(Failure(id: "tagged"), context: ["screen": "inbox", "attempt": "2"])
        reporter.captureMessage("slow start")
        try await interceptor.wait { $0.events.count >= 2 }
        let error = try #require(interceptor.events.first { $0.exceptions?.isEmpty == false })
        #expect(error.tags?["screen"] == "inbox")
        #expect(error.tags?["attempt"] == "2")
        #expect(error.environment == "test")
        #expect(error.releaseName == "com.example.tests@1.0+1")
        #expect(interceptor.events.contains { $0.message?.formatted == "slow start" })
    }

    @Test func theIdleHangIsDroppedAndARealHangIsSent() async throws {
        let (_, interceptor) = try startSentry()
        defer { SentrySDK.close() }
        SentrySDK.capture(event: AppHangFilterTests.idleHang)
        SentrySDK.capture(event: AppHangFilterTests.realHang)
        try await interceptor.wait { $0.dropped + $0.events.count >= 2 }
        #expect(interceptor.dropped == 1)
        #expect(interceptor.events.count == 1)
        #expect(interceptor.events.first?.exceptions?.first?.mechanism?.type == "AppHang")
    }

    @Test func breadcrumbsAndFailedRequestsLoseTheirQuery() async throws {
        let (_, interceptor) = try startSentry()
        defer { SentrySDK.close() }
        let breadcrumb = Breadcrumb(level: .info, category: "http")
        breadcrumb.setData(value: "https://api.example.test/search", key: "url")
        breadcrumb.setData(value: "q=private", key: "http.query")
        SentrySDK.addBreadcrumb(breadcrumb)
        let failed = Event(level: .error)
        let request = SentryRequest()
        request.url = "https://api.example.test/search"
        request.queryString = "q=private"
        failed.request = request
        SentrySDK.capture(event: failed)
        try await interceptor.wait { !$0.events.isEmpty }
        #expect(interceptor.breadcrumbs.first { $0.category == "http" }?.data?["http.query"] == nil)
        let sent = try #require(interceptor.events.first)
        #expect(sent.request?.queryString == nil)
        #expect(sent.breadcrumbs?.contains { $0.data?["http.query"] != nil } == false)
    }

    @Test func logLinesAtTheMinimumLevelAndAboveGoToSentryLogs() async throws {
        let (reporter, interceptor) = try startSentry(minimumLogLevel: .info)
        defer { SentrySDK.close() }
        for level in LogLevel.allCases {
            reporter.log(LogEntry(level: level, message: "line \(level)", category: "sync", attributes: ["k": "v"]))
        }
        try await interceptor.wait { $0.logs.count >= 5 }
        let logs = interceptor.logs
        #expect(logs.map(\.body) == ["line info", "line notice", "line warning", "line error", "line fault"])
        #expect(logs.map(\.level) == [.info, .info, .warn, .error, .fatal])
        #expect(logs.allSatisfy { $0.attributes["category"]?.value as? String == "sync" })
        #expect(logs.allSatisfy { $0.attributes["k"]?.value as? String == "v" })
    }

    @Test func debugLinesReachSentryWhenTheAppAsks() async throws {
        let (reporter, interceptor) = try startSentry(minimumLogLevel: .debug)
        defer { SentrySDK.close() }
        reporter.log(LogEntry(level: .debug, message: "fine detail", category: "sync"))
        try await interceptor.wait { !$0.logs.isEmpty }
        #expect(interceptor.logs.map(\.level) == [.debug])
    }

    @Test func anAppLogLineReachesSentryOnceItIsOn() async throws {
        let interceptor = Interceptor()
        let settings = SentrySettings(dsn: unreachableDSN, environment: "test")
        AppObservability.start(reporter: SentryReporter.start(settings) { interceptor.install(on: $0) })
        defer { SentrySDK.close() }
        AppLog(category: "launch").notice("ready https://api.example.test/inbox?token=secret")
        try await interceptor.wait { !$0.logs.isEmpty }
        #expect(interceptor.logs.map(\.body) == ["ready https://api.example.test/inbox"])
    }

    @Test func spansBecomeATransactionWithScrubbedChildren() async throws {
        let (reporter, interceptor) = try startSentry()
        defer { SentrySDK.close() }
        let root = reporter.startSpan(name: "inbox", operation: "load")
        root.setData("20", key: "count")
        let fetch = root.startChild(name: "GET https://api.example.test/inbox?cursor=abc", operation: "http.client")
        try #require(fetch as? SentryTimingSpan).span.setData(value: "cursor=abc", key: "http.query")
        root.mark("first-byte")
        root.mark("first-byte")
        fetch.finish(error: nil)
        root.finish(error: nil)
        try await interceptor.wait { $0.events.contains { $0.type == "transaction" } }

        let transaction = try #require(interceptor.events.first { $0.type == "transaction" })
        #expect(transaction.transaction == "inbox")
        let spans = interceptor.spans
        let sentFetch = try #require(spans.first { $0.operation == "http.client" })
        #expect(sentFetch.data["http.query"] == nil)
        #expect(sentFetch.spanDescription == "GET https://api.example.test/inbox")
        #expect(spans.filter { $0.operation == "first-byte" }.count == 1)
        let timedRoot = try #require(root as? SentryTimingSpan)
        #expect(timedRoot.span.data["count"] as? String == "20")
        #expect(timedRoot.span.status == .ok)
        #expect(spans.first { $0.operation == "first-byte" }?.startTimestamp == timedRoot.span.startTimestamp)
    }

    @Test func aFailedSpanFinishesWithAnErrorStatus() throws {
        let (reporter, _) = try startSentry()
        defer { SentrySDK.close() }
        let span = try #require(reporter.startSpan(name: "inbox", operation: "load") as? SentryTimingSpan)
        span.finish(error: Failure(id: "x"))
        #expect(span.span.status == .internalError)
        #expect(span.span.isFinished)
    }
}
