import Foundation
import OSLog

struct Failure: Error, Equatable {
    let id: String
}

/// Reads back what this process wrote to OSLog.
enum DeviceLog {
    /// The lines logged since `date` that contain `text`, waiting up to three seconds for the first to arrive.
    static func lines(containing text: String, since date: Date) async throws -> [OSLogEntryLog] {
        let predicate = NSPredicate(format: "composedMessage CONTAINS %@", text)
        for _ in 0..<30 {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let start = store.position(timeIntervalSinceEnd: date.timeIntervalSinceNow - 1)
            let entries = try store.getEntries(at: start, matching: predicate)
            let lines = entries.compactMap { $0 as? OSLogEntryLog }
            if !lines.isEmpty { return lines }
            try await Task.sleep(for: .milliseconds(100))
        }
        return []
    }
}
