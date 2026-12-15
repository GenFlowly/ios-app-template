import Foundation
import OSLog
import Testing
@testable import ObservabilityKit

/// `AppObservability` is one per process, so these run one at a time, each from a fresh start.
@Suite("App observability", .serialized)
struct AppObservabilityTests {
    init() {
        AppObservability.reset()
    }

    @Test func beforeStartEverythingGoesToOSLog() {
        #expect(!AppObservability.isStarted)
        #expect(AppObservability.reporter is OSLogReporter)
    }

    @Test func startInstallsTheReporterOnce() {
        let first = RecordingReporter()
        AppObservability.start(reporter: first)
        #expect(AppObservability.isStarted)
        #expect(AppObservability.reporter as? RecordingReporter === first)
        AppObservability.start(reporter: RecordingReporter())
        #expect(AppObservability.reporter as? RecordingReporter === first)
    }

    @Test func withNoReporterTheOSLogReporterStaysAndGetsTheError() async throws {
        AppObservability.start(reporter: nil)
        #expect(AppObservability.isStarted)
        #expect(AppObservability.reporter is OSLogReporter)
        let id = UUID().uuidString
        let since = Date()
        AppObservability.capture(Failure(id: id), context: ["screen": "inbox"])
        let line = try #require(try await DeviceLog.lines(containing: id, since: since).first)
        #expect(line.level == .error)
        #expect(line.composedMessage.hasSuffix(" screen=inbox"))
    }

    @Test func errorsAndMessagesGoToTheInstalledReporter() {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        AppObservability.capture(Failure(id: "a"), context: ["screen": "inbox"])
        AppObservability.capture(Failure(id: "b"))
        AppObservability.captureMessage("slow start")
        #expect(reporter.record.captured.map(\.error) == [Failure(id: "a"), Failure(id: "b")].map { String(reflecting: $0) })
        #expect(reporter.record.captured.map(\.context) == [["screen": "inbox"], [:]])
        #expect(reporter.record.messages == ["slow start"])
    }

    @Test func cancellationIsNotReportedByDefault() {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        AppObservability.capture(CancellationError())
        AppObservability.capture(URLError(.cancelled))
        AppObservability.capture(URLError(.timedOut))
        #expect(reporter.record.captured.count == 1)
    }

    @Test func theAppDecidesWhatElseIsIgnored() {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter) { error in
            AppObservability.isCancellation(error) || (error as? URLError)?.code == .notConnectedToInternet
        }
        AppObservability.capture(URLError(.notConnectedToInternet))
        AppObservability.capture(CancellationError())
        AppObservability.capture(Failure(id: "kept"))
        #expect(reporter.record.captured.map(\.error) == [String(reflecting: Failure(id: "kept"))])
    }

    @Test func cancellationCoversTheBridgedURLError() {
        #expect(AppObservability.isCancellation(CancellationError()))
        #expect(AppObservability.isCancellation(URLError(.cancelled)))
        #expect(AppObservability.isCancellation(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        #expect(!AppObservability.isCancellation(URLError(.timedOut)))
        #expect(!AppObservability.isCancellation(Failure(id: "x")))
    }

    @Test func measureFinishesTheSpanAndReturnsTheResult() throws {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        let count = AppObservability.measure("inbox", operation: "load") { span in
            span.setData("20", key: "count")
            return 20
        }
        #expect(count == 20)
        let span = try #require(reporter.record.spans.first)
        #expect(span.name == "inbox")
        #expect(span.operation == "load")
        #expect(span.record.data == ["count": "20"])
        #expect(span.record.finishes == [nil])
    }

    @Test func measureFinishesAFailedSpanAndRethrows() throws {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        #expect(throws: Failure(id: "sync")) {
            try AppObservability.measure("inbox", operation: "load") { _ in throw Failure(id: "sync") }
        }
        #expect(try #require(reporter.record.spans.first).record.finishes == [String(reflecting: Failure(id: "sync"))])
    }

    @Test func asyncMeasureFinishesTheSpanAndReturnsTheResult() async throws {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        let page = try await AppObservability.measure("inbox", operation: "load") { span in
            try await Task.sleep(for: .milliseconds(1))
            span.mark("first-byte")
            return "page"
        }
        #expect(page == "page")
        let span = try #require(reporter.record.spans.first)
        #expect(span.record.marks == ["first-byte"])
        #expect(span.record.finishes == [nil])
    }

    @Test func asyncMeasureFinishesAFailedSpanAndRethrows() async throws {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        await #expect(throws: Failure(id: "async")) {
            try await AppObservability.measure("inbox", operation: "load") { _ in
                try await Task.sleep(for: .milliseconds(1))
                throw Failure(id: "async")
            }
        }
        #expect(try #require(reporter.record.spans.first).record.finishes == [String(reflecting: Failure(id: "async"))])
    }

    @Test func startSpanUsesTheInstalledReporter() throws {
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        let span = AppObservability.startSpan(name: "inbox", operation: "load")
        _ = span.startChild(name: "decode", operation: "json")
        span.finish(error: nil)
        let recorded = try #require(reporter.record.spans.first)
        #expect(recorded.record.children.map(\.operation) == ["json"])
    }

    @Test func anAppLogMadeBeforeStartUsesTheReporterInstalledLater() {
        let log = AppLog(category: "launch")
        let reporter = RecordingReporter()
        AppObservability.start(reporter: reporter)
        log.info("ready")
        #expect(reporter.record.logs == [LogEntry(level: .info, message: "ready", category: "launch")])
    }
}
