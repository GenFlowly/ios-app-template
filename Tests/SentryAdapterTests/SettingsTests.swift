import Foundation
import Sentry
import Testing
@testable import ObservabilityKit
@testable import SentryAdapter

/// A DSN in Sentry's format whose host can't resolve (RFC 2606), so nothing leaves the machine.
let unreachableDSN = "https://public@sentry.invalid/1"

@Suite("Release name")
struct ReleaseNameTests {
    @Test func itIsBundleIDAtVersionPlusBuild() {
        #expect(SentrySettings.releaseName(bundleID: "com.example.notes", version: "1.4.0", build: "212") == "com.example.notes@1.4.0+212")
    }

    @Test func anyMissingPartMeansNoName() {
        #expect(SentrySettings.releaseName(bundleID: nil, version: "1.4.0", build: "212") == nil)
        #expect(SentrySettings.releaseName(bundleID: "com.example.notes", version: nil, build: "212") == nil)
        #expect(SentrySettings.releaseName(bundleID: "com.example.notes", version: "1.4.0", build: nil) == nil)
        #expect(SentrySettings.releaseName(bundleID: "com.example.notes", version: "", build: "212") == nil)
    }

    @Test func itIsReadFromTheBundlesInfoPlist() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "Release-\(UUID().uuidString).bundle")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let info: [String: Any] = [
            "CFBundleIdentifier": "com.example.notes",
            "CFBundleShortVersionString": "2.0.1",
            "CFBundleVersion": "7",
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: directory.appending(path: "Info.plist"))
        let bundle = try #require(Bundle(url: directory))
        #expect(SentrySettings.releaseName(of: bundle) == "com.example.notes@2.0.1+7")
    }

    @Test func theDefaultComesFromTheMainBundle() {
        let settings = SentrySettings(dsn: nil, environment: "local")
        #expect(settings.releaseName == SentrySettings.releaseName(of: .main))
    }
}

@Suite("Sentry settings")
struct SentrySettingsTests {
    @Test func defaultsSampleEveryTraceAndSendInfoLogsUp() {
        let settings = SentrySettings(dsn: unreachableDSN, environment: "development")
        #expect(settings.tracesSampleRate == 1.0)
        #expect(settings.minimumLogLevel == .info)
        #expect(settings.apiHosts.isEmpty)
        #expect(settings.environment == "development")
    }

    @Test func aBlankDSNIsNoDSN() {
        #expect(SentrySettings(dsn: nil, environment: "local").usableDSN == nil)
        #expect(SentrySettings(dsn: "", environment: "local").usableDSN == nil)
        #expect(SentrySettings(dsn: " \n", environment: "local").usableDSN == nil)
        #expect(SentrySettings(dsn: " \(unreachableDSN) ", environment: "local").usableDSN == unreachableDSN)
    }

    @Test func noDSNMeansNoOptions() {
        #expect(SentryReporter.options(for: SentrySettings(dsn: nil, environment: "local")) == nil)
        #expect(SentryReporter.options(for: SentrySettings(dsn: "  ", environment: "local")) == nil)
    }

    @Test func aDSNSentryCannotParseMeansNoOptions() {
        #expect(SentryReporter.options(for: SentrySettings(dsn: "not a dsn", environment: "local")) == nil)
        #expect(SentryReporter.options(for: SentrySettings(dsn: "REPLACE_WITH_SENTRY_DSN", environment: "local")) == nil)
    }

    @Test func optionsKeepPersonalDataOutAndTurnEverythingOn() throws {
        let settings = SentrySettings(
            dsn: unreachableDSN,
            environment: "production",
            apiHosts: [URL(string: "https://api.example.test")!],
            tracesSampleRate: 0.25,
            releaseName: "com.example.notes@1.0+1"
        )
        let options = try #require(SentryReporter.options(for: settings))
        #expect(options.dsn == unreachableDSN)
        #expect(options.environment == "production")
        #expect(options.releaseName == "com.example.notes@1.0+1")
        #expect(options.sendDefaultPii == false)
        #expect(options.enableCrashHandler)
        #expect(options.enableAppHangTracking)
        #expect(options.enableAutoSessionTracking)
        #expect(options.enableLogs)
        #expect(options.tracesSampleRate == 0.25)
        #expect(options.beforeSend != nil)
        #expect(options.beforeSendSpan != nil)
        #expect(options.beforeSendLog != nil)
        #expect(options.beforeBreadcrumb != nil)
    }

    @Test func onlyTheAppsServersAreFailedRequestAndTraceTargets() throws {
        let settings = SentrySettings(
            dsn: unreachableDSN,
            environment: "production",
            apiHosts: [URL(string: "https://api.example.test")!, URL(string: "http://localhost:8080")!]
        )
        let options = try #require(SentryReporter.options(for: settings))
        let patterns = { (targets: [Any]) in targets.compactMap { ($0 as? NSRegularExpression)?.pattern } }
        let expected = SentryFailedRequests.targets(settings.apiHosts).map(\.pattern)
        #expect(patterns(options.failedRequestTargets) == expected)
        #expect(patterns(options.tracePropagationTargets) == expected)
        #expect(expected.count == 2)
    }

    @Test func withNoServersNoRequestIsATarget() throws {
        let options = try #require(SentryReporter.options(for: SentrySettings(dsn: unreachableDSN, environment: "local")))
        #expect(options.failedRequestTargets.isEmpty)
        #expect(options.tracePropagationTargets.isEmpty)
    }

    @Test func theSampleRateStaysBetweenZeroAndOne() throws {
        let high = try #require(SentryReporter.options(for: SentrySettings(dsn: unreachableDSN, environment: "local", tracesSampleRate: 3)))
        let low = try #require(SentryReporter.options(for: SentrySettings(dsn: unreachableDSN, environment: "local", tracesSampleRate: -1)))
        #expect(high.tracesSampleRate == 1)
        #expect(low.tracesSampleRate == 0)
    }
}
