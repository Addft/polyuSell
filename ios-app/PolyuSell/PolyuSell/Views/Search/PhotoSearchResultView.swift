//
//  PhotoSearchResultView.swift
//  PolyuSell
//
//  Created by HUAHUA on 25/11/2026.
//

import SwiftUI

struct PhotoSearchResultView: View {
    let queryImage: UIImage

    @Environment(ItemStore.self) var itemStore
    @Environment(\.dismiss) var dismiss

    @State private var results: [Item] = []
    @State private var isLoading = true
    @State private var err: String?
    @State private var selectedItem: Item?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(uiImage: queryImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading) {
                    Text("Searching by photo")
                        .font(.headline)
                    Text("Nomic vision embedding")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Searching visually…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err {
                ContentUnavailableView {
                    Label("Search failed", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(err)
                } actions: {
                    Button("Try Again") { Task { await run() } }
                        .buttonStyle(.borderedProminent)
                }
            } else if results.isEmpty {
                ContentUnavailableView(
                    "No visual matches",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("Try a different photo or use text search.")
                )
            } else {
                ScrollView {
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
        .navigationTitle("Visual Search")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.glass)
            }
        }
        .fullScreenCover(item: $selectedItem) { item in
            ItemDetailView(item: item)
        }
        .task { await run() }
    }

    private func run() async {
        print("🟢 [PhotoResult] task started")
        isLoading = true
        err = nil
        results = []
        do {
            let r = try await itemStore.semanticSearch(image: queryImage)
            print("🟢 [PhotoResult] got \(r.count) results")
            results = r
        } catch {
            print("🔴 [PhotoResult] error: \(error)")
            err = error.localizedDescription
        }
        isLoading = false
        print("🟢 [PhotoResult] task finished")
    }
}
