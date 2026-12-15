import Foundation

/// One entry in the example list. Its title and note are the person's own text, so they're never translated.
struct Item: Identifiable, Equatable, Sendable {
    let id: UUID
    var title: String
    var note: String

    init(id: UUID = UUID(), title: String, note: String = "") {
        self.id = id
        self.title = title
        self.note = note
    }

    static let samples = [
        Item(title: "Pick a palette", note: "Replace the placeholder colours in Assets.xcassets/Palette."),
        Item(title: "Name the app", note: "Fill in the app section of AGENTS.md."),
        Item(title: "Ship a build", note: "Push to development to upload to TestFlight."),
    ]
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
