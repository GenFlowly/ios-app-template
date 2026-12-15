import Foundation

/// Reads typed config values from an Info.plist. The values are copied when the reader is made, so it's cheap to
/// keep and safe to share.
///
/// ```swift
/// let config = ConfigReader()
/// let apiBaseURL = try config.value(Config.apiBaseURL)
/// ```
public struct ConfigReader: Sendable {
    enum Entry: Sendable, Equatable {
        case text(String)
        case notText(type: String)
    }

    private let entries: [String: Entry]

    /// Reads `bundle`'s Info.plist.
    public init(bundle: Bundle = .main) {
        self.init(infoDictionary: bundle.infoDictionary ?? [:])
    }

    /// Reads `infoDictionary`, as tests and previews pass it.
    public init(infoDictionary: [String: Any]) {
        entries = infoDictionary.mapValues(Self.entry)
    }

    /// The value of `key`. Throws when it's missing or a placeholder and `Value` isn't optional, or when it isn't a
    /// `Value`.
    public func value<Value>(_ key: ConfigKey<Value>) throws(ConfigError) -> Value {
        guard let entry = entries[key.name] else {
            guard let absent = Value.whenAbsent else { throw .missing(key: key.name) }
            return absent
        }
        switch entry {
        case .notText(let type):
            throw .invalid(key: key.name, value: type, expected: Value.expected)
        case .text(let raw):
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if Placeholder.matches(text) {
                guard let absent = Value.whenAbsent else { throw .placeholder(key: key.name, value: text) }
                return absent
            }
            guard let value = Value.decode(text) else {
                throw .invalid(key: key.name, value: text, expected: Value.expected)
            }
            return value
        }
    }

    /// Every problem with `keys`, in their order.
    public func problems(_ keys: [any AnyConfigKey]) -> [ConfigError] {
        keys.compactMap { $0.problem(in: self) }
    }

    private static func entry(_ value: Any) -> Entry {
        switch value {
        case let text as String:
            return .text(text)
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID():
            return .text(number.boolValue ? "YES" : "NO")
        case let number as NSNumber:
            return .text(number.stringValue)
        default:
            return .notText(type: "\(type(of: value))")
        }
    }
}

/// A value that was never filled in: empty, `REPLACE_WITH_…`, or a `$(…)` that Xcode didn't expand.
enum Placeholder {
    static func matches(_ text: String) -> Bool {
        text.isEmpty || text.contains("REPLACE_WITH_") || text.contains("$(") || text.contains("${")
    }
}

/// What's wrong with one config value.
public enum ConfigError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The key isn't in Info.plist at all.
    case missing(key: String)
    /// The key is there but was never filled in: empty, `REPLACE_WITH_…`, or an unexpanded `$(…)`.
    case placeholder(key: String, value: String)
    /// The key holds something that isn't the expected type.
    case invalid(key: String, value: String, expected: String)

    /// The Info.plist key.
    public var key: String {
        switch self {
        case .missing(let key), .placeholder(let key, _), .invalid(let key, _, _): key
        }
    }

    /// The problem without the value, safe for a log that leaves the device.
    public var summary: String {
        switch self {
        case .missing(let key): "\(key) is missing from Info.plist"
        case .placeholder(let key, _): "\(key) is still a placeholder"
        case .invalid(let key, _, let expected): "\(key) isn't \(expected)"
        }
    }

    /// The problem with the value, for the developer.
    public var description: String {
        switch self {
        case .missing: "\(summary): add it to the stage's xcconfig and to Info.plist as $(\(key))"
        case .placeholder(_, let value) where value.isEmpty: "\(summary): it's empty"
        case .placeholder(_, let value), .invalid(_, let value, _): "\(summary): \"\(value)\""
        }
    }
}
