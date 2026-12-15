import Foundation

/// A value the app reads from Info.plist, which takes it from the stage's xcconfig. The type parameter is the type
/// the value reads as, so a call site can't read a URL as a string or a flag as a URL. An optional type, such as
/// `ConfigKey<String?>`, is a value the app can do without.
///
/// ```swift
/// enum Config {
///     static let apiBaseURL = ConfigKey<URL>("API_BASE_URL")
///     static let sentryDSN = ConfigKey<String?>("SENTRY_DSN")
///     static let stage = ConfigKey<Stage>("APP_STAGE")
/// }
/// ```
public struct ConfigKey<Value: ConfigValue>: AnyConfigKey, Hashable, CustomStringConvertible {
    /// The Info.plist key.
    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    public var description: String { name }

    public func problem(in reader: ConfigReader) -> ConfigError? {
        do {
            _ = try reader.value(self)
            return nil
        } catch {
            return error
        }
    }
}

/// A `ConfigKey` of any value type, so the launch check can take every key the app reads in one list.
public protocol AnyConfigKey: Sendable {
    var name: String { get }

    /// What's wrong with this key's value in `reader`, or nil when it reads.
    func problem(in reader: ConfigReader) -> ConfigError?
}

/// A type a config value can read as. String, URL, Bool and Int conform, as do their optionals and any enum with a
/// string raw value that declares the conformance (`enum Stage: String, ConfigValue`).
public protocol ConfigValue: Sendable {
    /// The value `text` holds, or nil when it isn't one. `text` is trimmed, and never empty or a placeholder.
    static func decode(_ text: String) -> Self?

    /// What a valid value looks like, for error messages, such as "a URL with a scheme and a host".
    static var expected: String { get }

    /// What a missing or placeholder value reads as. Nil, the default, makes the value required.
    static var whenAbsent: Self? { get }
}

public extension ConfigValue {
    static var whenAbsent: Self? { nil }
}

extension String: ConfigValue {
    public static func decode(_ text: String) -> String? { text }
    public static var expected: String { "text" }
}

extension URL: ConfigValue {
    /// A URL with a scheme and a host. Catches the xcconfig trap where `//` starts a comment, so
    /// `https://api.example.com` arrives as `https:` unless it's written `https:/$()/api.example.com`.
    public static func decode(_ text: String) -> URL? {
        guard let url = URL(string: text), url.scheme?.isEmpty == false, url.host()?.isEmpty == false else { return nil }
        return url
    }

    public static var expected: String { "a URL with a scheme and a host" }
}

extension Bool: ConfigValue {
    public static func decode(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "yes", "true", "1": true
        case "no", "false", "0": false
        default: nil
        }
    }

    public static var expected: String { "YES or NO" }
}

extension Int: ConfigValue {
    public static func decode(_ text: String) -> Int? { Int(text) }
    public static var expected: String { "a whole number" }
}

extension Optional: ConfigValue where Wrapped: ConfigValue {
    public static func decode(_ text: String) -> Wrapped?? {
        Wrapped.decode(text).map { .some($0) }
    }

    public static var expected: String { Wrapped.expected }
    public static var whenAbsent: Wrapped?? { .some(nil) }
}

public extension ConfigValue where Self: RawRepresentable, RawValue: ConfigValue {
    static func decode(_ text: String) -> Self? {
        RawValue.decode(text).flatMap(Self.init(rawValue:))
    }

    static var expected: String { "a \(Self.self)" }
}

public extension ConfigValue where Self: RawRepresentable & CaseIterable, RawValue: ConfigValue {
    static var expected: String { "one of " + allCases.map { "\($0.rawValue)" }.joined(separator: ", ") }
}
