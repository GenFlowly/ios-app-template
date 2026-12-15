import ObservabilityKit
import Sentry

/// The Sentry-backed implementation of ObservabilityKit's seam.
public enum SentryAdapter {
    public static let name = "SentryAdapter"
    public static var sdkName: String { SentrySDK.isEnabled ? "sentry (enabled)" : "sentry" }
}
