import Foundation
import OSLog
import Testing
@testable import ObservabilityKit

@Suite("OSLog reporter")
struct OSLogReporterTests {
    @Test func aCapturedErrorReachesOSLogWithItsContext() async throws {
        let id = UUID().uuidString
        let subsystem = "tests.\(id)"
        let since = Date()
        OSLogReporter(subsystem: subsystem).capture(Failure(id: id), context: ["screen": "inbox", "attempt": "2"])
        let line = try #require(try await DeviceLog.lines(containing: id, since: since).first)
        #expect(line.subsystem == subsystem)
        #expect(line.category == "errors")
        #expect(line.level == .error)
        #expect(line.composedMessage.hasPrefix("captured error: "))
        #expect(line.composedMessage.hasSuffix(" attempt=2 screen=inbox"))
    }

    @Test func aMessageReachesOSLogAsANotice() async throws {
        let id = UUID().uuidString
        let since = Date()
        OSLogReporter(subsystem: "tests.\(id)", category: "checks").captureMessage("sync took a while \(id)")
        let line = try #require(try await DeviceLog.lines(containing: id, since: since).first)
        #expect(line.category == "checks")
        #expect(line.level == .notice)
        #expect(line.composedMessage == "sync took a while \(id)")
    }

    @Test func theErrorIsDescribedWithItsTypeAndSortedContext() {
        let text = OSLogReporter.describe(Failure(id: "x"), context: ["b": "2", "a": "1"])
        #expect(text == "captured error: \(String(reflecting: Failure(id: "x"))) a=1 b=2")
        #expect(OSLogReporter.describe(Failure(id: "x"), context: [:]) == "captured error: \(String(reflecting: Failure(id: "x")))")
    }

    @Test func itsSpansAreSignposts() {
        let span = OSLogReporter().startSpan(name: "inbox", operation: "load")
        #expect(span is SignpostSpan)
    }

    @Test func aSpanFinishesOnceAndIgnoresLaterFinishes() throws {
        let span = try #require(OSLogReporter().startSpan(name: "inbox", operation: "load") as? SignpostSpan)
        span.setData("20", key: "count")
        span.mark("first-byte")
        span.mark("first-byte")
        #expect(!span.isFinished)
        span.finish(error: nil)
        #expect(span.isFinished)
        span.finish(error: Failure(id: "late"))
        #expect(span.isFinished)
    }

    @Test func aFailedSpanFinishes() throws {
        let span = try #require(OSLogReporter().startSpan(name: "inbox", operation: "load") as? SignpostSpan)
        span.finish(error: Failure(id: "x"))
        #expect(span.isFinished)
    }

    @Test func childrenAreSignpostsToo() throws {
        let parent = OSLogReporter().startSpan(name: "inbox", operation: "load")
        let child = try #require(parent.startChild(name: "decode", operation: "json") as? SignpostSpan)
        child.finish(error: nil)
        parent.finish(error: nil)
        #expect(child.isFinished)
    }

    @Test func theSummaryGivesTheDurationOutcomeAndData() {
        #expect(SignpostSpan.summary(of: "load inbox", elapsed: .milliseconds(1234)) == "load inbox took 1234 ms")
        #expect(SignpostSpan.summary(of: "load inbox", elapsed: .microseconds(1600)) == "load inbox took 2 ms")
        let failed = SignpostSpan.summary(
            of: "load inbox", elapsed: .seconds(2), error: Failure(id: "x"), data: ["page": "1", "count": "20"]
        )
        #expect(failed == "load inbox took 2000 ms failed: \(String(reflecting: Failure(id: "x"))) count=20 page=1")
    }
}

@Suite("Reporter defaults")
struct ReporterDefaultTests {
    @Test func aReporterWithoutTimingHandsOutUntimedSpans() {
        let span = MinimalReporter().startSpan(name: "inbox", operation: "load")
        #expect(span is UntimedSpan)
        #expect(span.startChild(name: "decode", operation: "json") is UntimedSpan)
        span.mark("first-byte")
        span.setData("1", key: "page")
        span.finish(error: nil)
    }

    @Test func aReporterWithoutALogStoreIgnoresLogLines() {
        MinimalReporter().log(LogEntry(level: .info, message: "hello", category: "tests"))
        OSLogReporter().log(LogEntry(level: .info, message: "hello", category: "tests"))
    }

    @Test func levelsRunFromDebugToFault() {
        #expect(LogLevel.allCases == [.debug, .info, .notice, .warning, .error, .fault])
        #expect(LogLevel.allCases.sorted() == LogLevel.allCases)
        #expect(LogLevel.warning > .notice)
        #expect(!(LogLevel.error < .info))
    }

    @Test func aLogEntryKeepsWhatItWasGiven() {
        let entry = LogEntry(level: .warning, message: "slow", category: "sync", attributes: ["ms": "900"])
        #expect(entry.level == .warning)
        #expect(entry.message == "slow")
        #expect(entry.category == "sync")
        #expect(entry.attributes == ["ms": "900"])
        #expect(LogEntry(level: .info, message: "m", category: "c").attributes.isEmpty)
    }

    @Test func theDefaultSubsystemIsTheBundleID() {
        #expect(DefaultSubsystem.name == Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName)
    }
}
