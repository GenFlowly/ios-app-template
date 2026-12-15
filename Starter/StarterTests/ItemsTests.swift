import Foundation
import Testing
@testable import Starter

@MainActor
@Suite("Items")
struct ItemsTests {
    private let now = Date(timeIntervalSince1970: 1_772_355_600)
    private var samples: [Item] { Item.samples(now: now) }

    @Test func startsWithWhatTheStoreHolds() {
        let model = ItemsViewModel(store: InMemoryItemStore(items: samples))
        #expect(model.items == samples)
        #expect(!model.isEmpty)
    }

    @Test func addingAppendsAndSaves() {
        let store = InMemoryItemStore()
        let model = ItemsViewModel(store: store, now: { [now] in now })
        #expect(model.isEmpty)
        let item = model.add(title: "Milk")
        #expect(item.added == now)
        #expect(model.items.map(\.title) == ["Milk"])
        #expect(store.load() == [item])
        #expect(model.item(item.id) == item)
    }

    @Test func deletingRemovesOnlyThatItemAndSaves() {
        let store = InMemoryItemStore(items: samples)
        let model = ItemsViewModel(store: store)
        model.delete(samples[1].id)
        #expect(model.items == [samples[0], samples[2]])
        #expect(store.load() == model.items)
        #expect(model.item(samples[1].id) == nil)
    }

    @Test func anItemWithoutANoteHasAnEmptyOne() {
        #expect(Item(title: "x", added: now).note == "")
    }

    @Test func samplesWereAddedOverTheThreeDaysBefore() {
        #expect(samples.map { now.timeIntervalSince($0.added) / 86_400 } == [3, 2, 1])
        #expect(samples == Item.samples(now: now))
    }

    @Test func theDefaultClockIsNow() {
        let item = ItemsViewModel(store: InMemoryItemStore()).add(title: "Now")
        #expect(abs(item.added.timeIntervalSinceNow) < 60)
    }
}
