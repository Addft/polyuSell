//
//  ItemDetailView.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/11/2026.
//


import SwiftUI
import Supabase

struct ItemDetailView: View {
    @Environment(AuthManager.self) var authVM
    @Environment(ItemStore.self) var itemStore
    @Environment(ChatStore.self) var chatStore
    @Environment(\.dismiss) var dismiss

    @State private var currentItem: Item
    @State private var showEdit = false
    @State private var showMarkSoldConfirm = false
    @State private var isMarkingSold = false
    @State private var actionError: String?

    @State var activeConversation: Conversation?
    @State var isStartingChat = false

    init(item: Item) {
        _currentItem = State(initialValue: item)
    }

    var isSeller: Bool { authVM.currentUser?.id == currentItem.sellerId }
    var isSaved:  Bool { itemStore.savedItemIds.contains(currentItem.id) }

    var shareMessage: String {
        var lines = ["Check out \"\(currentItem.title)\" on PolyuSell — HK$ \(Int(currentItem.price))"]
        if let desc = currentItem.description, !desc.isEmpty {
            lines.append(desc)
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            VStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !currentItem.photos.isEmpty {
                            TabView {
                                ForEach(currentItem.photos.sorted(by: { $0.order < $1.order })) { photo in
                                    let url = try? supabase.storage
                                        .from("item-photos")
                                        .getPublicURL(path: photo.storagePath)
                                    AsyncImage(url: url) { phase in
                                        if let img = phase.image {
                                            img.resizable().scaledToFill()
                                        } else {
                                            Color(.secondarySystemBackground)
                                        }
                                    }
                                }
                            }
                            .tabViewStyle(.page)
                            .frame(height: 300)
                            .clipped()
                        } else {
                            Color(.secondarySystemBackground).frame(height: 300)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("HK$ \(currentItem.price, specifier: "%.0f")")
                                    .font(.title.bold())
                                    .foregroundStyle(.red)
                                Spacer()
                                if currentItem.status == .sold {
                                    Text("SOLD")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.red.opacity(0.15), in: .capsule)
                                        .foregroundStyle(.red)
                                }
                            }

                            Text(currentItem.title)
                                .font(.title2.bold())

                            HStack {
                                Text("Condition: \(currentItem.condition.rawValue)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(currentItem.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Divider()

                            Text("Description").font(.headline)
                            Text(currentItem.description ?? "No description provided.")
                                .font(.body)
                                .foregroundStyle(.secondary)

                            Divider()

                            Text("Transaction Methods").font(.headline)
                            if let f = currentItem.fulfillment {
                                if f.acceptsFaceToFace {
                                    Label {
                                        Text(f.placeName ?? "Face to Face")
                                    } icon: {
                                        Image(systemName: "figure.2.arms.open")
                                    }
                                    .foregroundStyle(.secondary)
                                }
                                if f.acceptsShipping {
                                    Label("Shipping available", systemImage: "shippingbox")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.horizontal)

                        if let seller = currentItem.seller {
                            NavigationLink(destination: SellerProfileView(seller: seller)) {
                                HStack(spacing: 12) {
                                    AvatarView(url: seller.avatarUrl, w: 50, version: seller.updatedAt)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(seller.name).font(.headline)
                                        Text("@\(seller.username)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    HStack(spacing: 2) {
                                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                                        Text(String(format: "%.1f", seller.averageRating ?? 0))
                                        Text("(\(seller.ratingCount ?? 0))")
                                            .foregroundStyle(.secondary)
                                    }
                                    .font(.subheadline)
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(.tertiary)
                                }
                                .padding()
                                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal)
                            .padding(.bottom, 30)
                        }
                    }
                }

                HStack {
                    Button {
                        guard let userId = authVM.currentUser?.id else { return }
                        Task { try? await itemStore.toggleSave(itemId: currentItem.id, userId: userId) }
                    } label: {
                        Image(systemName: isSaved ? "heart.fill" : "heart")
                            .font(.title)
                            .foregroundStyle(isSaved ? .red : .primary)
                            .padding(10)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)

                    if isSeller {
                        Button {} label: {
                            Spacer()
                            Text(currentItem.status == .sold
                                 ? "Item is sold"
                                 : "This is your item")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .padding()
                            Spacer()
                        }
                        .disabled(true)
                    } else {
                        Button {
                            guard let userId = authVM.currentUser?.id else { return }
                            isStartingChat = true
                            Task {
                                do {
                                    let convo = try await chatStore.getOrCreateConversation(
                                        item: currentItem, buyerId: userId
                                    )
                                    activeConversation = convo
                                } catch {
                                    print("Failed to start chat: \(error)")
                                }
                                isStartingChat = false
                            }
                        } label: {
                            Spacer()
                            if isStartingChat {
                                ProgressView().padding()
                            } else {
                                Text("Chat").padding().font(.title3)
                            }
                            Spacer()
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(isStartingChat || currentItem.status != .active)
                    }
                }
                .padding()
                .background(Color(.systemBackground))
                .shadow(color: .secondary.opacity(0.5), radius: 20)
                .fullScreenCover(item: $activeConversation) { convo in
                    ChatDetailView(conversation: convo)
                }
            }
            .navigationTitle("Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.glass)
                }

                ToolbarItem {
                    Menu {
                        if isSeller {
                            Button("Edit") { showEdit = true }
                            if currentItem.status == .active {
                                Button("Mark as sold", role: .destructive) {
                                    showMarkSoldConfirm = true
                                }
                            }
                        }
                        ShareLink(item: shareMessage) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        if isMarkingSold {
                            ProgressView()
                        } else {
                            Image(systemName: "ellipsis")
                        }
                    }
                    .disabled(isMarkingSold)
                }
            }
        }
        .confirmationDialog(
            "Mark this item as sold?",
            isPresented: $showMarkSoldConfirm,
            titleVisibility: .visible
        ) {
            Button("Mark as sold", role: .destructive) {
                Task { await markAsSold() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It will be removed from the feed and other buyers will no longer be able to make offers.")
        }
        .alert("Error",
               isPresented: Binding(
                   get: { actionError != nil },
                   set: { if !$0 { actionError = nil } }
               ),
               actions: { Button("OK") { actionError = nil } },
               message: { Text(actionError ?? "") })
        .sheet(isPresented: $showEdit, onDismiss: {
            Task {
                if let refreshed = try? await itemStore.fetchItem(id: currentItem.id) {
                    currentItem = refreshed
                }
            }
        }) {
            PublishSheet(editingItem: currentItem)
        }
    }

    func markAsSold() async {
        isMarkingSold = true
        defer { isMarkingSold = false }
        do {
            currentItem = try await itemStore.markAsSold(itemId: currentItem.id)
            // Refresh feed so the sold item drops out
            if let userId = authVM.currentUser?.id {
                try? await itemStore.fetchItems(excludeSellerId: userId)
            }
        } catch {
            actionError = error.localizedDescription
        }
    }
}
