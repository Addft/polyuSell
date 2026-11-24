//
//  DealOfferSheet.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI

// MARK: - Deal sheet (unchanged)
struct DealOfferSheet: View {
    @Environment(\.dismiss) var dismiss
    let itemTitle: String
    let listedPrice: Double
    let onSend: (Double) -> Void

    @State private var amount: String

    init(itemTitle: String, listedPrice: Double, onSend: @escaping (Double) -> Void) {
        self.itemTitle = itemTitle
        self.listedPrice = listedPrice
        self.onSend = onSend
        _amount = State(initialValue: String(format: "%.0f", listedPrice))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Item") {
                    Text(itemTitle)
                    Text("Listed price: HK$ \(listedPrice, specifier: "%.0f")")
                        .foregroundStyle(.secondary)
                }
                Section("Your Offer") {
                    HStack {
                        Text("HK$")
                        TextField("Amount", text: $amount)
                            .keyboardType(.decimalPad)
                    }
                }
            }
            .navigationTitle("Make a Deal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Send Offer") {
                        if let value = Double(amount), value > 0 {
                            onSend(value)
                            dismiss()
                        }
                    }
                    .disabled((Double(amount) ?? 0) <= 0)
                }
            }
        }
    }
}

// MARK: - NEW: Review prompt card (buyer sees this after deal accepted)
struct ReviewPromptCard: View {
    let sellerName: String
    let onWrite: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "star.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Deal complete!")
                        .font(.subheadline.bold())
                    Text("Leave a review for \(sellerName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Button(action: onWrite) {
                Text("Write a Review")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
        }
        .padding()
        .frame(maxWidth: 320)
        .background(Color(.tertiarySystemBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .clipShape(.rect(cornerRadius: 14))
    }
}

// MARK: - NEW: Review sheet (stars + comment)
struct ReviewSheet: View {
    @Environment(\.dismiss) var dismiss
    let sellerName: String
    let onSubmit: (Int, String) -> Void

    @State private var rating: Int = 0
    @State private var comment: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Rating") {
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { star in
                            Button {
                                rating = star
                            } label: {
                                Image(systemName: star <= rating ? "star.fill" : "star")
                                    .font(.title2)
                                    .foregroundStyle(star <= rating ? .yellow : .gray)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Comment (optional)") {
                    TextField(
                        "How was your experience with \(sellerName)?",
                        text: $comment,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                }
            }
            .navigationTitle("Leave a Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Submit") {
                        onSubmit(rating, comment.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .disabled(rating == 0)
                }
            }
        }
    }
}
