//
//  ChatListView.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/11/2026.
//

import SwiftUI
import Supabase

struct ChatListView: View {
    @Environment(AuthManager.self) var authVM
    @Environment(ChatStore.self) var chatStore
    @Environment(ItemStore.self) var itemStore

    @State var conversations: [Conversation] = []
    @State var isLoading = true
    @State var activeConversation: Conversation?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                } else if conversations.isEmpty {
                    ContentUnavailableView(
                        "No Chats",
                        systemImage: "bubble.left.and.bubble.right",
                        description: Text("Start a conversation by finding an item.")
                    )
                } else {
                    List {
                        ForEach(conversations) { convo in
                            ChatRowView(
                                conversation: convo,
                                currentUserId: authVM.currentUser?.id,
                                onOpenChat: { activeConversation = convo }
                            )
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await loadData() }
                }
            }
            .navigationTitle("Chats")
            .fullScreenCover(item: $activeConversation, onDismiss: {
                Task { await loadData() }
            }) { convo in
                ChatDetailView(conversation: convo)
            }
        }
        .task { await loadData() }
    }

    func loadData() async {
        guard let userId = authVM.currentUser?.id else { return }
        if conversations.isEmpty { isLoading = true }
        do {
            let all = try await chatStore.fetchConversations(userId: userId)
            conversations = all.filter { $0.lastMessage != nil }
        } catch {
            print("Failed to load conversations: \(error)")
        }
        isLoading = false
    }
}

struct ChatRowView: View {
    let conversation: Conversation
    let currentUserId: UUID?
    let onOpenChat: () -> Void

    var otherUser: Profile? {
        if currentUserId == conversation.buyerId {
            return conversation.seller
        } else {
            return conversation.buyer
        }
    }

    var itemCoverURL: URL? {
        guard let path = conversation.item?.photos
            .min(by: { $0.order < $1.order })?.storagePath else { return nil }
        return try? supabase.storage.from("item-photos").getPublicURL(path: path)
    }

    var formattedDate: String {
        let f = DateFormatter()
        if Calendar.current.isDateInToday(conversation.lastMessageAt) {
            f.dateFormat = "HH:mm"
        } else if Calendar.current.isDateInYesterday(conversation.lastMessageAt) {
            return "Yesterday"
        } else {
            f.dateFormat = "MMM d"
        }
        return f.string(from: conversation.lastMessageAt)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Avatar → SellerProfileView
            if let other = otherUser {
                NavigationLink {
                    SellerProfileView(seller: other)
                } label: {
                    AvatarView(url: other.avatarUrl, w: 50, version: other.updatedAt)
                }
                .buttonStyle(.plain)
                .navigationLinkIndicatorVisibility(.hidden)
            } else {
                AvatarView(url: nil, w: 50, version: nil)
            }

            // Row body → open chat
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(otherUser?.name ?? "Unknown User")
                            .font(.headline)
                            .lineLimit(1)
                        Spacer()
                        Text(formattedDate)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(conversation.lastMessage ?? "No messages yet")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if let itemTitle = conversation.item?.title {
                        Text("Regarding: \(itemTitle)")
                            .font(.caption2)
                            .foregroundStyle(.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.1), in: .rect(cornerRadius: 4))
                            .lineLimit(1)
                    }
                }

                if let coverURL = itemCoverURL {
                    AsyncImage(url: coverURL) { phase in
                        if let img = phase.image {
                            img.resizable().scaledToFill()
                        } else {
                            Color(.secondarySystemBackground)
                        }
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(.rect(cornerRadius: 8))
                } else {
                    Color(.secondarySystemBackground)
                        .frame(width: 50, height: 50)
                        .clipShape(.rect(cornerRadius: 8))
                        .overlay {
                            Image(systemName: "photo").foregroundStyle(.gray)
                        }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { onOpenChat() }
        }
        .padding(.vertical, 4)
    }
}
