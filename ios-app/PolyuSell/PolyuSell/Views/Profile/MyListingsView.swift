//
//  MyListingsView.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI

struct MyListingsView: View {
    let user: Profile
    @Environment(ItemStore.self) var itemStore

    @State private var items: [Item] = []
    @State private var isLoading = true
    @State private var err: String?
    @State private var selectedItem: Item?

    var activeItems: [Item] { items.filter { $0.status == .active } }
    var soldItems:   [Item] { items.filter { $0.status == .sold } }
    var draftItems:  [Item] { items.filter { $0.status == .draft } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if isLoading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                } else if let err {
                    ContentUnavailableView(
                        "Couldn't load items",
                        systemImage: "exclamationmark.triangle",
                        description: Text(err)
                    )
                    .padding(.top, 40)
                } else if items.isEmpty {
                    ContentUnavailableView(
                        "No items yet",
                        systemImage: "shippingbox",
                        description: Text("Items you publish will appear here.")
                    )
                    .padding(.top, 40)
                } else {
                    if !activeItems.isEmpty {
                        section(title: "Active", items: activeItems)
                    }
                    if !soldItems.isEmpty {
                        section(title: "Sold", items: soldItems)
                    }
                    if !draftItems.isEmpty {
                        section(title: "Draft", items: draftItems)
                    }
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("My Items")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $selectedItem, onDismiss: {
            Task { await load() }
        }) { item in
            ItemDetailView(item: item)
        }
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    func section(title: String, items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.headline)
                Text("\(items.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(.tertiarySystemBackground), in: .capsule)
                Spacer()
            }
            .padding(.horizontal)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 20),
                    GridItem(.flexible(), spacing: 20)
                ],
                spacing: 16
            ) {
                ForEach(items) { item in
                    ItemCard(item: item)
                        .overlay(alignment: .topLeading) {
                            if item.status == .sold {
                                Text("SOLD")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .foregroundStyle(.white)
                                    .background(Color.red.opacity(0.9), in: .capsule)
                                    .padding(10)
                            } else if item.status == .draft {
                                Text("DRAFT")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .foregroundStyle(.white)
                                    .background(Color.gray.opacity(0.9), in: .capsule)
                                    .padding(10)
                            }
                        }
                        .onTapGesture { selectedItem = item }
                }
            }
            .padding(.horizontal)
        }
    }

    func load() async {
        isLoading = items.isEmpty
        err = nil
        do {
            items = try await itemStore.fetchMyItems(sellerId: user.id)
        } catch {
            err = error.localizedDescription
        }
        isLoading = false
    }
}
