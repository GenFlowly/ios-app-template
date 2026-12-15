import Foundation
import ObservabilityKit

/// What the app tells Sentry at launch. Every value comes from the app's config; none has a default that names a
/// project, host or stage.
public struct SentrySettings: Sendable, Equatable {
    /// The project's DSN. Sentry stays off when it's nil or blank.
    public var dsn: String?
    /// The stage the build talks to, such as "development". Sentry's environment.
    public var environment: String
    /// The app's own servers. Only their 5xx responses become failed-request events, and only requests to them carry
    /// trace headers.
    public var apiHosts: [URL]
    /// The share of traces sent, from 0 to 1.
    public var tracesSampleRate: Double
    /// The least severe `AppLog` level sent on to Sentry's logs. Lower levels stay in OSLog.
    public var minimumLogLevel: LogLevel
    /// The release the events belong to, `bundleID@version+build`. It must match the release the lane uploads the
    /// dSYMs to.
    public var releaseName: String?

    public init(
        dsn: String?,
        environment: String,
        apiHosts: [URL] = [],
        tracesSampleRate: Double = 1.0,
        minimumLogLevel: LogLevel = .info,
        releaseName: String? = SentrySettings.releaseName(of: .main)
    ) {
        self.dsn = dsn
        self.environment = environment
        self.apiHosts = apiHosts
        self.tracesSampleRate = tracesSampleRate
        self.minimumLogLevel = minimumLogLevel
        self.releaseName = releaseName
    }

    /// The DSN with surrounding whitespace removed, or nil when there's none.
    var usableDSN: String? {
        guard let trimmed = dsn?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// `bundleID@version+build` from `bundle`'s Info.plist, or nil when one of the three is missing.
    public static func releaseName(of bundle: Bundle) -> String? {
        releaseName(
            bundleID: bundle.bundleIdentifier,
            version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        )
    }

    static func releaseName(bundleID: String?, version: String?, build: String?) -> String? {
        guard let bundleID, let version, let build, ![bundleID, version, build].contains(where: \.isEmpty) else {
            return nil
        }
        return "\(bundleID)@\(version)+\(build)"
    }
}
