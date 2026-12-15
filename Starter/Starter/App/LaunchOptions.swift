import Foundation

/// What UI tests and previews can ask of a launch: a fresh state, seeded data, and a settings store of their own.
struct LaunchOptions: Equatable {
    enum Seed: String { case sample, empty }

    var seed: Seed = .sample
    var defaultsSuite: String?
    var resetSettings = false

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        if let value = Self.value(after: "-starterSeed", in: arguments), let seed = Seed(rawValue: value) { self.seed = seed }
        defaultsSuite = Self.value(after: "-starterDefaults", in: arguments)
        resetSettings = arguments.contains("-starterReset")
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}
