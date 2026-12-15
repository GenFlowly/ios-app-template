import Foundation

/// One entry in the example list. Its title and note are the person's own text, so they're never translated.
struct Item: Identifiable, Equatable, Sendable {
    let id: UUID
    var title: String
    var note: String
    let added: Date

    init(id: UUID = UUID(), title: String, note: String = "", added: Date) {
        self.id = id
        self.title = title
        self.note = note
        self.added = added
    }

    private static func sampleID(_ number: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)")!
    }

    /// The seeded list, added over the three days before `now`.
    static func samples(now: Date) -> [Item] {
        let day: TimeInterval = 24 * 60 * 60
        return [
            Item(id: sampleID(1), title: "Pick a palette", note: "Replace the placeholder colours in Assets.xcassets/Palette.", added: now - 3 * day),
            Item(id: sampleID(2), title: "Name the app", note: "Fill in the app section of AGENTS.md.", added: now - 2 * day),
            Item(id: sampleID(3), title: "Ship a build", note: "Push to development to upload to TestFlight.", added: now - day),
        ]
    }
}

/// Where items are kept. The starter keeps them in memory; an app swaps in its own store.
protocol ItemStore: AnyObject {
    func load() -> [Item]
    func save(_ items: [Item])
}

final class InMemoryItemStore: ItemStore {
    private var items: [Item]

    init(items: [Item] = []) {
        self.items = items
    }

    func load() -> [Item] { items }
    func save(_ items: [Item]) { self.items = items }
}
