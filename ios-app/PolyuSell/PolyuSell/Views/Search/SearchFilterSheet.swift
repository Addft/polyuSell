//
//  SearchFilterSheet.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI

struct SearchFilterSheet: View {
    @Binding var filters: SearchFilters

    @Environment(\.dismiss) var dismiss
    @Environment(CategoryStore.self) var categoryStore

    @State private var minPriceText = ""
    @State private var maxPriceText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Price Range (HK$)") {
                    HStack(spacing: 8) {
                        Text("HK$").foregroundStyle(.secondary)
                        TextField("Min", text: $minPriceText).keyboardType(.numberPad)
                        Text("–").foregroundStyle(.secondary)
                        Text("HK$").foregroundStyle(.secondary)
                        TextField("Max", text: $maxPriceText).keyboardType(.numberPad)
                    }
                }

                Section("Category") {
                    Picker("Category", selection: $filters.categoryId) {
                        Text("Any").tag(nil as Int?)
                        ForEach(categoryStore.categoriesForBrowsing) { cat in
                            Text(cat.name).tag(cat.id as Int?)
                        }
                    }
                    .onChange(of: filters.categoryId) { _, _ in
                        filters.subcategoryId = nil
                    }

                    if let catId = filters.categoryId,
                       let subs = categoryStore.subcategoriesByCategory
                            .first(where: { $0.key == catId }) {
                        Picker("Subcategory", selection: $filters.subcategoryId) {
                            Text("Any").tag(nil as Int?)
                            ForEach(Array(subs.value)) { s in
                                Text(s.name).tag(s.id as Int?)
                            }
                        }
                    }
                }

                Section("Location District") {
                    Picker("District", selection: $filters.district) {
                        Text("Any").tag(nil as HKDistrict?)
                        ForEach(HKDistrict.all) { d in
                            Text(d.name).tag(d as HKDistrict?)
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        filters.reset()
                        minPriceText = ""
                        maxPriceText = ""
                    }
                    .foregroundStyle(.red)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Apply") {
                        apply()
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear {
                if let min = filters.minPrice { minPriceText = String(format: "%.0f", min) }
                if let max = filters.maxPrice { maxPriceText = String(format: "%.0f", max) }
            }
        }
    }

    func apply() {
        filters.minPrice = Double(minPriceText.trimmingCharacters(in: .whitespaces))
        filters.maxPrice = Double(maxPriceText.trimmingCharacters(in: .whitespaces))
        if let minP = filters.minPrice, let maxP = filters.maxPrice, minP > maxP {
            filters.minPrice = maxP
            filters.maxPrice = minP
        }
    }
}


