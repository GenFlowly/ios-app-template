import Foundation
import OSLog
import os
@testable import ObservabilityKit

/// A reporter that keeps everything it's given.
final class RecordingReporter: ErrorReporter {
    struct Captured: Sendable {
        let error: String
        let context: [String: String]
    }

    struct Record: Sendable {
        var captured: [Captured] = []
        var messages: [String] = []
        var logs: [LogEntry] = []
        var spans: [RecordingSpan] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: Record())

    var record: Record { state.withLock { $0 } }

    func capture(_ error: any Error, context: [String: String]) {
        state.withLock { $0.captured.append(Captured(error: String(reflecting: error), context: context)) }
    }

    func captureMessage(_ message: String) {
        state.withLock { $0.messages.append(message) }
    }

    func log(_ entry: LogEntry) {
        state.withLock { $0.logs.append(entry) }
    }

    func startSpan(name: String, operation: String) -> any TimingSpan {
        let span = RecordingSpan(name: name, operation: operation)
        state.withLock { $0.spans.append(span) }
        return span
    }
}

/// A span that keeps what happened to it.
final class RecordingSpan: TimingSpan {
    struct Record: Sendable {
        var marks: [String] = []
        var data: [String: String] = [:]
        var children: [RecordingSpan] = []
        var finishes: [String?] = []
    }

    let name: String
    let operation: String
    private let state = OSAllocatedUnfairLock(initialState: Record())

    init(name: String, operation: String) {
        self.name = name
        self.operation = operation
    }

    var record: Record { state.withLock { $0 } }

    func startChild(name: String, operation: String) -> any TimingSpan {
        let child = RecordingSpan(name: name, operation: operation)
        state.withLock { $0.children.append(child) }
        return child
    }

    func mark(_ operation: String) { state.withLock { $0.marks.append(operation) } }
    func setData(_ value: String, key: String) { state.withLock { $0.data[key] = value } }
    func finish(error: (any Error)?) { state.withLock { $0.finishes.append(error.map { String(reflecting: $0) }) } }
}

/// A reporter that implements only what the protocol requires.
struct MinimalReporter: ErrorReporter {
    func capture(_ error: any Error, context: [String: String]) {}
    func captureMessage(_ message: String) {}
}

struct Failure: Error, Equatable {
    let id: String
}

/// Reads back what this process wrote to OSLog.
enum DeviceLog {
    /// The lines logged since `date` that contain `text`, waiting up to three seconds for `count` of them to arrive.
    static func lines(containing text: String, since date: Date, count: Int = 1) async throws -> [OSLogEntryLog] {
        let predicate = NSPredicate(format: "composedMessage CONTAINS %@", text)
        for _ in 0..<30 {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let start = store.position(timeIntervalSinceEnd: date.timeIntervalSinceNow - 1)
            let entries = try store.getEntries(at: start, matching: predicate)
            let lines = entries.compactMap { $0 as? OSLogEntryLog }
            if lines.count >= count { return lines }
            try await Task.sleep(for: .milliseconds(100))
        }
        return []
    }
}
