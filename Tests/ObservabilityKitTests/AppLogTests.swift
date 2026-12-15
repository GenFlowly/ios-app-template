import Foundation
import OSLog
import Testing
@testable import ObservabilityKit

@Suite("App log")
struct AppLogTests {
    @Test func everyLevelGoesToTheReporterWithItsCategoryAndAttributes() {
        let reporter = RecordingReporter()
        let log = AppLog(category: "sync", subsystem: "tests.app-log", reporter: { reporter })
        log.debug("d", attributes: ["k": "1"])
        log.info("i")
        log.notice("n")
        log.warning("w")
        log.error("e")
        log.fault("f")
        log.log(.info, "direct", attributes: ["k": "2"])
        #expect(reporter.record.logs == [
            LogEntry(level: .debug, message: "d", category: "sync", attributes: ["k": "1"]),
            LogEntry(level: .info, message: "i", category: "sync"),
            LogEntry(level: .notice, message: "n", category: "sync"),
            LogEntry(level: .warning, message: "w", category: "sync"),
            LogEntry(level: .error, message: "e", category: "sync"),
            LogEntry(level: .fault, message: "f", category: "sync"),
            LogEntry(level: .info, message: "direct", category: "sync", attributes: ["k": "2"]),
        ])
        #expect(log.category == "sync")
    }

    @Test func lineGoesToOSLogWithItsAttributes() async throws {
        let id = UUID().uuidString
        let subsystem = "tests.\(id)"
        let since = Date()
        let log = AppLog(category: "sync", subsystem: subsystem, reporter: { MinimalReporter() })
        log.error("upload failed \(id)", attributes: ["status": "503", "attempt": "3"])
        let line = try #require(try await DeviceLog.lines(containing: id, since: since).first)
        #expect(line.subsystem == subsystem)
        #expect(line.category == "sync")
        #expect(line.level == .error)
        #expect(line.composedMessage == "upload failed \(id) attempt=3 status=503")
    }

    @Test func eachLevelMapsToItsOSLogLevel() async throws {
        let id = UUID().uuidString
        let since = Date()
        let log = AppLog(category: "levels", subsystem: "tests.\(id)", reporter: { MinimalReporter() })
        log.notice("notice \(id)")
        log.warning("warning \(id)")
        log.fault("fault \(id)")
        let lines = try await DeviceLog.lines(containing: id, since: since, count: 3)
        let levels = Dictionary(lines.map { (String($0.composedMessage.prefix { $0 != " " }), $0.level) }) { first, _ in first }
        #expect(levels["notice"] == .notice)
        #expect(levels["warning"] == .error)
        #expect(levels["fault"] == .fault)
    }
}
