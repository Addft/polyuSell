//
//  SearchHistoryStore.swift
//  PolyuSell
//
//  Created by HUAHUA on 24/11/2026.
//

import Foundation
import Observation
import SwiftUI

struct SearchFilters: Equatable {
    var minPrice: Double? = nil
    var maxPrice: Double? = nil
    var categoryId: Int? = nil
    var subcategoryId: Int? = nil 
    var district: HKDistrict? = nil

    var isActive: Bool {
        minPrice != nil || maxPrice != nil || categoryId != nil || district != nil
    }

    var activeCount: Int {
        var n = 0
        if minPrice != nil || maxPrice != nil { n += 1 }
        if categoryId != nil { n += 1 }
        if district != nil { n += 1 }
        return n
    }

    mutating func reset() { self = SearchFilters() }
}

enum SearchSorter: String, CaseIterable, Identifiable {
    case relevance   = "Relevance"
    case priceLow    = "Price ↑"
    case priceHigh   = "Price ↓"
    case newest      = "Newest"

    var id: String { rawValue }
}

@Observable
final class SearchHistoryStore {
    private let storageKey = "polyusell.searchHistory"
    private let maxEntries = 10

    var items: [String] = [] {
        didSet { UserDefaults.standard.set(items, forKey: storageKey) }
    }

    init() {
        self.items = UserDefaults.standard.stringArray(forKey: storageKey) ?? []
    }

    func add(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var copy = items.filter { $0.lowercased() != t.lowercased() }
        copy.insert(t, at: 0)
        items = Array(copy.prefix(maxEntries))
    }

    func remove(_ term: String) {
        items.removeAll { $0 == term }
    }

    func remove(atOffsets offsets: IndexSet) {
        items.remove(atOffsets: offsets)
    }

    func clear() {
        items = []
    }
}
