import Foundation
import Observation

/// The example list's state: what's in it, and adding and deleting.
@MainActor
@Observable
final class ItemsViewModel {
    private(set) var items: [Item]
    private let store: ItemStore
    private let now: @Sendable () -> Date

    init(store: ItemStore, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.now = now
        items = store.load()
    }

    var isEmpty: Bool { items.isEmpty }

    @discardableResult
    func add(title: String) -> Item {
        let item = Item(title: title, added: now())
        items.append(item)
        store.save(items)
        return item
    }

    func delete(_ id: Item.ID) {
        items.removeAll { $0.id == id }
        store.save(items)
    }

    func item(_ id: Item.ID) -> Item? { items.first { $0.id == id } }
}
