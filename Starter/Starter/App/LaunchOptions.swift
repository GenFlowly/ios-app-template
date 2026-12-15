import Foundation

/// What UI tests and previews can ask of a launch: a fresh state, seeded data, a settings store of their own, and a
/// fixed clock (`-starterNow 2026-03-01T09:00:00Z`) so dates on screen are the same on every run.
struct LaunchOptions: Equatable {
    enum Seed: String { case sample, empty }

    var seed: Seed = .sample
    var defaultsSuite: String?
    var resetSettings = false
    var now: Date?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        if let value = Self.value(after: "-starterSeed", in: arguments), let seed = Seed(rawValue: value) { self.seed = seed }
        defaultsSuite = Self.value(after: "-starterDefaults", in: arguments)
        resetSettings = arguments.contains("-starterReset")
        now = Self.value(after: "-starterNow", in: arguments).flatMap { try? Date($0, strategy: .iso8601) }
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}
