import Foundation
import Observation

/// The example list's state: what's in it, and adding and deleting.
@MainActor
@Observable
final class ItemsViewModel {
    private(set) var items: [Item]
    private let store: ItemStore

    init(store: ItemStore) {
        self.store = store
        items = store.load()
    }

    var isEmpty: Bool { items.isEmpty }

    @discardableResult
    func add(title: String) -> Item {
        let item = Item(title: title)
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
