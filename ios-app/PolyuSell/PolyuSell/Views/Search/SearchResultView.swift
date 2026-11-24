//
//  SearchResultView.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI
import CoreLocation
import Supabase

struct SearchResultView: View {
    let query: String

    @Environment(ItemStore.self) var itemStore
    @Environment(AuthManager.self) var authVM
    @Environment(CategoryStore.self) var categoryStore
    @Environment(\.dismiss) var dismiss

    @State private var filters: SearchFilters
    @State private var sorter: SearchSorter = .relevance
    @State private var showFilters = false
    @State private var selectedItem: Item?
    @State private var semanticResults: [Item]? = nil   // nil = not yet fetched
    
    init(query: String, presetCategoryId: Int? = nil, presetSubcategoryId: Int? = nil) {
        self.query = query
        var f = SearchFilters()
        f.categoryId = presetCategoryId
        f.subcategoryId = presetSubcategoryId
        _filters = State(initialValue: f)
    }

    var body: some View {
        VStack(spacing: 0) {
            sorterBar
            resultsArea
        }
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.glass)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showFilters = true } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "slider.horizontal.3")
                        if filters.activeCount > 0 {
                            Text("\(filters.activeCount)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(4)
                                .background(.red, in: .circle)
                                .offset(x: 8, y: -8)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            SearchFilterSheet(filters: $filters)
        }
        .fullScreenCover(item: $selectedItem) { item in
            ItemDetailView(item: item)
        }
        .task {
            if itemStore.items.isEmpty {
                try? await itemStore.fetchItems(excludeSellerId: authVM.currentUser?.id)
            }
        }
        .task(id: query) {
            let trimmed = query.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { semanticResults = nil; return }
            semanticResults = await itemStore.semanticSearch(query: trimmed)
        }
    }

    // MARK: - Sorter row

    private var sorterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchSorter.allCases) { s in
                    Button {
                        withAnimation { sorter = s }
                    } label: {
                        Text(s.rawValue)
                            .font(.subheadline)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                sorter == s
                                    ? Color.accentColor
                                    : Color(.tertiarySystemBackground),
                                in: .capsule
                            )
                            .foregroundStyle(sorter == s ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    // MARK: - Results
    @ViewBuilder
    private var resultsArea: some View {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let results = computeResults()

        if results.isEmpty {
            emptyStateView(trimmed: trimmed)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(), count: 2)) {
                    ForEach(results) { item in
                        ItemCard(item: item)
                            .onTapGesture { selectedItem = item }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 20)
            }
        }
    }

    @ViewBuilder
    private func emptyStateView(trimmed: String) -> some View {
        if itemStore.items.isEmpty {
            // Truly nothing in the app
            ContentUnavailableView(
                "No items yet",
                systemImage: "shippingbox",
                description: Text("Be the first to list something on PolyuSell.")
            )
        } else {
            // Filtered/queried down to zero — actionable "Clear Filters"
            ContentUnavailableView {
                Label("No results", systemImage: "magnifyingglass")
            } description: {
                Text(emptyDescription(trimmed: trimmed))
            } actions: {
                if filters.isActive {
                    Button("Clear Filters") { filters.reset() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func emptyDescription(trimmed: String) -> String {
        if !trimmed.isEmpty && filters.isActive {
            return "No items match \"\(trimmed)\" with your current filters."
        } else if !trimmed.isEmpty {
            return "No items match \"\(trimmed)\". Try another keyword."
        } else if filters.isActive {
            return "No items match your current filters."
        } else {
            return "No items available."
        }
    }
    // MARK: - Core

    private func computeResults() -> [Item] {
        // 1) Base set: semantic if available, otherwise all cached items
        var items = semanticResults ?? itemStore.items

        // 2) Filters (unchanged)
        if let minP = filters.minPrice { items = items.filter { $0.price >= minP } }
        if let maxP = filters.maxPrice { items = items.filter { $0.price <= maxP } }
        if let catId = filters.categoryId { items = items.filter { $0.cId == catId } }
        if let subId = filters.subcategoryId { items = items.filter { $0.subcategoryId == subId } }
        if let district = filters.district {
            let center = district.center
            items = items.filter { item in
                guard let lat = item.fulfillment?.latitude,
                      let lon = item.fulfillment?.longitude else { return false }
                return CLLocation(latitude: lat, longitude: lon).distance(from: center) <= district.radius
            }
        }

        // 3) Sorter (unchanged, but relevance uses the semantic order already)
        if sorter == .priceLow  { items.sort { $0.price < $1.price } }
        if sorter == .priceHigh { items.sort { $0.price > $1.price } }
        if sorter == .newest   { items.sort { $0.createdAt > $1.createdAt } }

        return items
    }
}
