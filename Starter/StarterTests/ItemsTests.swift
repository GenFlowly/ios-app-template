import Testing
@testable import Starter

@MainActor
@Suite("Items")
struct ItemsTests {
    @Test func startsWithWhatTheStoreHolds() {
        let model = ItemsViewModel(store: InMemoryItemStore(items: Item.samples))
        #expect(model.items == Item.samples)
        #expect(!model.isEmpty)
    }

    @Test func addingAppendsAndSaves() {
        let store = InMemoryItemStore()
        let model = ItemsViewModel(store: store)
        #expect(model.isEmpty)
        let item = model.add(title: "Milk")
        #expect(model.items.map(\.title) == ["Milk"])
        #expect(store.load() == [item])
        #expect(model.item(item.id) == item)
    }

    @Test func deletingRemovesOnlyThatItemAndSaves() {
        let store = InMemoryItemStore(items: Item.samples)
        let model = ItemsViewModel(store: store)
        model.delete(Item.samples[1].id)
        #expect(model.items == [Item.samples[0], Item.samples[2]])
        #expect(store.load() == model.items)
        #expect(model.item(Item.samples[1].id) == nil)
    }

    @Test func anItemWithoutANoteHasAnEmptyOne() {
        #expect(Item(title: "x").note == "")
    }
}
