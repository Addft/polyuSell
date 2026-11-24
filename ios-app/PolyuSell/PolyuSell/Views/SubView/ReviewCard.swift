//
//  ReviewCard.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI

struct ReviewCard: View {
    let review: Review
    /// Pass a fixed width for horizontal scrolls; pass `nil` for full-width list rows.
    var fixedWidth: CGFloat? = nil

    var body: some View {
        if let fixedWidth {
            cardContent
                .frame(width: fixedWidth, alignment: .leading)
                .frame(minHeight: 150, alignment: .topLeading)
        } else {
            cardContent
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                AvatarView(
                    url: review.reviewer?.avatarUrl,
                    w: 30,
                    version: review.reviewer?.updatedAt
                )
                Text(review.reviewer?.name ?? "Anonymous")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Spacer()
            }

            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { i in
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(i <= review.rating ? .yellow : .secondary)
                }
            }

            if let comment = review.comment, !comment.isEmpty {
                Text(comment)
                    .font(.callout)
                    .lineLimit(fixedWidth == nil ? nil : 4)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 0)

            Text(review.createdAt.formatted(date: .abbreviated, time: .omitted))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
    }
}


//
//  AllReviewsView.swift
//  PolyuSell
//

import SwiftUI

struct AllReviewsView: View {
    let user: Profile
    @Environment(ItemStore.self) var itemStore

    @State private var reviews: [Review] = []
    @State private var isLoading = true
    @State private var err: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if isLoading {
                    ProgressView().padding(.top, 40)
                } else if let err {
                    ContentUnavailableView(
                        "Couldn't load reviews",
                        systemImage: "exclamationmark.triangle",
                        description: Text(err)
                    )
                    .padding(.top, 40)
                } else if reviews.isEmpty {
                    ContentUnavailableView(
                        "No reviews yet",
                        systemImage: "star",
                        description: Text("Reviews from past buyers will appear here.")
                    )
                    .padding(.top, 40)
                } else {
                    ForEach(reviews) { review in
                        ReviewCard(review: review)     // full width
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .navigationTitle("\(user.name)'s Reviews")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
        }
        .refreshable {
            await load()
        }
    }

    func load() async {
        isLoading = reviews.isEmpty
        err = nil
        do {
            reviews = try await itemStore.fetchReviews(sellerId: user.id)
        } catch {
            err = error.localizedDescription
        }
        isLoading = false
    }
}

