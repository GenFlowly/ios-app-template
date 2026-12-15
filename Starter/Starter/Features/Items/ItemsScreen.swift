import DesignKit
import SwiftUI

/// The example list: items with a detail screen, an add button and swipe to delete.
struct ItemsScreen: View {
    @Environment(\.theme) private var theme
    let model: ItemsViewModel

    var body: some View {
        NavigationStack {
            Group {
                if model.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(theme.colors.background)
            .navigationTitle(Text("Items", comment: "[items] Tab and title of the list of items. One or two words."))
            .navigationDestination(for: Item.ID.self) { id in
                if let item = model.item(id) { ItemDetailScreen(item: item) }
            }
            .toolbar {
                Button {
                    model.add(title: String(localized: "New item", comment: "[items] Title given to an item the person just added, until they rename it."))
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel(Text("Add item", comment: "[items] Toolbar button that adds a new item. Read by VoiceOver."))
                }
                .accessibilityIdentifier("items.add")
            }
        }
    }

    private var list: some View {
        List {
            Section {
                ForEach(model.items) { item in
                    NavigationLink(value: item.id) {
                        Text(verbatim: item.title)
                            .themeFont(.body)
                            .foregroundStyle(theme.colors.textPrimary)
                            .accessibilityIdentifier("user.item.title")
                    }
                    .listRowBackground(theme.colors.surface)
                    .swipeActions {
                        Button(role: .destructive) {
                            model.delete(item.id)
                        } label: {
                            Text("Delete", comment: "[items] Swipe action that deletes an item.")
                        }
                    }
                    .accessibilityIdentifier("user.items.row")
                }
            } footer: {
                Text("\(model.items.count) items", comment: "[items] Footer under the list: how many items there are. %lld is the count.")
                    .themeFont(.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .accessibilityIdentifier("items.count")
            }
        }
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("items.list")
    }

    private var emptyState: some View {
        VStack(spacing: theme.spacing.s) {
            Text("No items yet", comment: "[items] Title shown when the list is empty.")
                .themeFont(.headline)
                .foregroundStyle(theme.colors.textPrimary)
            Text("Add an item with the + button.", comment: "[items] Hint under the empty list's title, pointing to the + button in the toolbar.")
                .themeFont(.body)
                .foregroundStyle(theme.colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("items.empty")
    }
}

/// One item's title and note.
struct ItemDetailScreen: View {
    @Environment(\.theme) private var theme
    let item: Item

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.m) {
                Text(verbatim: item.title)
                    .themeFont(.title)
                    .foregroundStyle(theme.colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("user.detail.title")
                if !item.note.isEmpty {
                    Text(verbatim: item.note)
                        .themeFont(.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .accessibilityIdentifier("user.detail.note")
                }
                Text("Added \(item.added, format: .dateTime.day().month(.wide).year())", comment: "[items.detail] When the item was added. %@ is the date, written the way the person's language writes dates.")
                    .themeFont(.caption)
                    .foregroundStyle(theme.colors.textSecondary)
                    .accessibilityIdentifier("detail.added")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(theme.spacing.l)
        }
        .background(theme.colors.background)
        .navigationBarTitleDisplayMode(.inline)
    }
}
