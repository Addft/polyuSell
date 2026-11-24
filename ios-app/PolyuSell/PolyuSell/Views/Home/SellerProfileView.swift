//
//  SellerProfileView.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/11/2026.
//
//

import SwiftUI
import Supabase

struct SellerProfileView: View {
    let seller: Profile
    @Environment(ItemStore.self) var itemStore

    @State var reviews: [Review] = []
    @State var items: [Item] = []
    @State var isLoading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                // ── 1. Header: avatar, name, username ──────────────
                VStack(spacing: 8) {
                    AvatarView(url: seller.avatarUrl, w: 80, version: seller.updatedAt)
                    Text(seller.name)
                        .font(.title.bold())
                    Text("@\(seller.username)")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top)

                // ── 2. Aggregate rating ────────────────────────────
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        let rounded = seller.averageRating?.rounded(.toNearestOrAwayFromZero) ?? 0
                        ForEach(1...5, id: \.self) { index in
                            Image(systemName: "star.fill")
                                .foregroundStyle(Int(rounded) >= index ? .yellow : .secondary)
                        }
                        Text(String(format: "%.1f", seller.averageRating ?? 0))
                            .font(.title3.bold())
                            .padding(.leading, 4)
                    }
                    Text("\(seller.ratingCount ?? 0) reviews")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                .padding(.horizontal)

                // ── 3. Recent reviews (horizontal) ─────────────────
                VStack(alignment: .leading, spacing: 12) {
                    Text("Recent Reviews")
                        .font(.headline)
                        .padding(.horizontal)

                    if isLoading {
                        ProgressView().padding(.horizontal)
                    } else if reviews.isEmpty {
                        Text("No reviews yet.")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(Array(reviews.prefix(8))) { review in
                                    ReviewCard(review: review, fixedWidth: 260)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                // ── 4. Items (horizontal scroll of ItemCard) ───────
                VStack(alignment: .leading, spacing: 12) {
                    Text("Items")
                        .font(.headline)
                        .padding(.horizontal)

                    if isLoading {
                        ProgressView().padding(.horizontal)
                    } else if items.isEmpty {
                        Text("No items for sale.")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(items) { item in
                                    NavigationLink {
                                        ItemDetailView(item: item)
                                    } label: {
                                        ItemCard(item: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.bottom, 30)
            }
        }
        .navigationTitle("Seller Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadData()
        }
    }

    func loadData() async {
        isLoading = true

        async let reviewsReq = itemStore.fetchReviews(sellerId: seller.id)
        async let itemsReq   = itemStore.fetchItemsBySeller(sellerId: seller.id)

        do { reviews = try await reviewsReq }
        catch { print("Failed to load reviews: \(error)") }

        do { items = try await itemsReq }
        catch { print("Failed to load items: \(error)") }

        isLoading = false
    }
}
