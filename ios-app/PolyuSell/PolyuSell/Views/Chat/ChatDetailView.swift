//
//  ChatDetailView.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/11/2026.
//

import SwiftUI
import Supabase

struct ChatDetailView: View {
    let conversation: Conversation
    @Environment(AuthManager.self) var authVM
    @Environment(ChatStore.self) var chatStore
    @Environment(ItemStore.self) var itemStore
    @Environment(\.dismiss) var dismiss

    @State var messages: [Message] = []
    @State var inputText = ""
    @State var isLoading = false

    @State var channel: RealtimeChannelV2?
    @State var showDealSheet = false
    @State var actionError: String?

    // Review flow
    @State var hasReviewedItem: Bool? = nil   // nil = checking, false = not reviewed, true = reviewed
    @State var showReviewSheet = false

    // MARK: - Role
    var isBuyer: Bool { authVM.currentUser?.id == conversation.buyerId }
    var isSeller: Bool { authVM.currentUser?.id == conversation.sellerId }

    // MARK: - Offer state
    var hasPendingOffer: Bool {
        messages.contains {
            $0.messageType == "offer" &&
            OfferPayload.parse($0.body)?.status == .pending
        }
    }
    var hasAcceptedOffer: Bool {
        messages.contains {
            $0.messageType == "offer" &&
            OfferPayload.parse($0.body)?.status == .accepted
        }
    }
    var canMakeDeal: Bool {
        isBuyer
        && conversation.item?.status == .active
        && !hasPendingOffer
        && !hasAcceptedOffer
    }

    // MARK: - Review prompt visibility
    var shouldShowReviewPrompt: Bool {
        isBuyer
        && hasAcceptedOffer
        && hasReviewedItem == false
    }

    var body: some View {
        NavigationStack {
            VStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(messages) { msg in
                                if msg.messageType == "offer" {
                                    OfferMessageCard(
                                        message: msg,
                                        isSender: msg.senderId == authVM.currentUser?.id,
                                        isSeller: isSeller,
                                        buyerName: conversation.buyer?.name ?? "Buyer",
                                        onAccept: { Task { await respond(to: msg, accept: true) } },
                                        onDecline: { Task { await respond(to: msg, accept: false) } }
                                    )
                                    .id(msg.id)
                                } else {
                                    MessageBubble(
                                        msg: msg,
                                        isMe: msg.senderId == authVM.currentUser?.id
                                    )
                                    .id(msg.id)
                                }
                            }

                            if shouldShowReviewPrompt {
                                ReviewPromptCard(
                                    sellerName: conversation.seller?.name ?? "Seller",
                                    onWrite: { showReviewSheet = true }
                                )
                                .id("review-prompt")
                            }
                        }
                        .padding()
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                // Composer
                HStack(spacing: 8) {
                    if canMakeDeal {
                        Button {
                            showDealSheet = true
                        } label: {
                            Image(systemName: "tag.fill")   // was: handshake
                                .font(.title2)
                                .foregroundStyle(.blue)
                        }
                        .accessibilityLabel("Make a Deal")
                    }

                    TextField("Type a message...", text: $inputText, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...4)

                    Button {
                        sendMessage()
                    } label: {
                        Image(systemName: "paperplane.fill").font(.title2)
                    }
                    .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding()
                .background(.ultraThinMaterial)
            }
            .navigationTitle(conversation.seller?.name ?? "Chat")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await loadMessages()
                await checkReviewStatus()
                await setupRealtime()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.glass)
                }
            }
            .sheet(isPresented: $showDealSheet) {
                DealOfferSheet(
                    itemTitle: conversation.item?.title ?? "this item",
                    listedPrice: conversation.item?.price ?? 0
                ) { amount in
                    Task { await sendOffer(amount: amount) }
                }
            }
            .sheet(isPresented: $showReviewSheet) {
                ReviewSheet(
                    sellerName: conversation.seller?.name ?? "Seller"
                ) { rating, comment in
                    Task { await submitReview(rating: rating, comment: comment) }
                }
            }
            .alert("Error",
                   isPresented: Binding(
                       get: { actionError != nil },
                       set: { if !$0 { actionError = nil } }
                   ),
                   actions: { Button("OK") { actionError = nil } },
                   message: { Text(actionError ?? "") })
            .onDisappear {
                Task { await channel?.unsubscribe() }
            }
        }
    }

    // MARK: - Data

    func loadMessages() async {
        isLoading = true
        defer { isLoading = false }
        do {
            messages = try await chatStore.fetchMessages(conversationId: conversation.id)
        } catch {
            print("Failed to load messages: \(error)")
        }
    }

    func checkReviewStatus() async {
        guard let userId = authVM.currentUser?.id else { return }
        do {
            let reviewed = try await itemStore.hasReviewed(
                itemId: conversation.itemId,
                reviewerId: userId
            )
            hasReviewedItem = reviewed
        } catch {
            print("Check review failed: \(error)")
            // Fail-safe: hide the prompt rather than risk duplicate reviews
            hasReviewedItem = true
        }
    }

    func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let userId = authVM.currentUser?.id else { return }
        inputText = ""

        let newId = UUID()
        let tempMsg = Message(
            id: newId,
            conversationId: conversation.id,
            senderId: userId,
            createdAt: Date(),
            body: text,
            imageUrl: nil,
            messageType: "text",
            readAt: nil
        )
        messages.append(tempMsg)

        Task {
            do {
                try await chatStore.sendMessage(
                    id: newId,
                    conversationId: conversation.id,
                    senderId: userId,
                    body: text
                )
            } catch {
                print("Send failed: \(error)")
                messages.removeAll { $0.id == newId }
            }
        }
    }

    func sendOffer(amount: Double) async {
        guard let userId = authVM.currentUser?.id else { return }
        let itemTitle = conversation.item?.title ?? "this item"
        let newId = UUID()
        let payload = OfferPayload(amount: amount, status: .pending, itemTitle: itemTitle)

        let temp = Message(
            id: newId,
            conversationId: conversation.id,
            senderId: userId,
            createdAt: Date(),
            body: payload.jsonString,
            imageUrl: nil,
            messageType: "offer",
            readAt: nil
        )
        messages.append(temp)

        do {
            try await chatStore.sendOffer(
                id: newId,
                conversationId: conversation.id,
                senderId: userId,
                amount: amount,
                itemTitle: itemTitle
            )
        } catch {
            print("Send offer failed: \(error)")
            messages.removeAll { $0.id == newId }
            actionError = error.localizedDescription
        }
    }

    func respond(to message: Message, accept: Bool) async {
        do {
            try await chatStore.respondToOffer(
                message: message,
                newStatus: accept ? .accepted : .declined,
                itemId: conversation.itemId
            )
            if var payload = OfferPayload.parse(message.body),
               let idx = messages.firstIndex(where: { $0.id == message.id }) {
                payload.status = accept ? .accepted : .declined
                messages[idx].body = payload.jsonString
            }
            // Prompt buyer to review right after a successful accept
            if accept && isBuyer {
                hasReviewedItem = false   // show the card immediately (if not already reviewed)
                await checkReviewStatus()
            }
        } catch {
            actionError = error.localizedDescription
        }
    }

    func submitReview(rating: Int, comment: String) async {
        guard let userId = authVM.currentUser?.id else { return }
        do {
            try await itemStore.submitReview(
                itemId: conversation.itemId,
                sellerId: conversation.sellerId,
                reviewerId: userId,
                rating: rating,
                comment: comment
            )
            hasReviewedItem = true
        } catch {
            actionError = error.localizedDescription
        }
    }

    // MARK: - Realtime (INSERT + UPDATE)

    func setupRealtime() async {
        let channel = supabase.channel("room:\(conversation.id.uuidString)")

        let inserts = channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "messages",
            filter: .eq("conversation_id", value: conversation.id.uuidString)
        )

        let updates = channel.postgresChange(
            UpdateAction.self,
            schema: "public",
            table: "messages",
            filter: .eq("conversation_id", value: conversation.id.uuidString)
        )

        self.channel = channel

        do {
            try await channel.subscribeWithError()

            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in
                    for await insert in inserts {
                        do {
                            let msg = try insert.record.decode(as: Message.self)
                            if !self.messages.contains(where: { $0.id == msg.id }) {
                                self.messages.append(msg)
                            }
                        } catch {
                            print("Realtime insert decode failed: \(error)")
                        }
                    }
                }

                group.addTask { @MainActor in
                    for await update in updates {
                        do {
                            let msg = try update.record.decode(as: Message.self)
                            if let idx = self.messages.firstIndex(where: { $0.id == msg.id }) {
                                self.messages[idx] = msg
                            }
                        } catch {
                            print("Realtime update decode failed: \(error)")
                        }
                    }
                }
            }
        } catch {
            print("Realtime subscribe failed: \(error)")
        }
    }
}

// MARK: - Existing bubble (unchanged)
struct MessageBubble: View {
    let msg: Message
    let isMe: Bool
    var body: some View {
        HStack {
            if isMe { Spacer() }
            Text(msg.body ?? "")
                .padding(12)
                .background(isMe ? Color.accentColor : Color(.secondarySystemBackground))
                .foregroundStyle(isMe ? .white : .primary)
                .clipShape(.rect(cornerRadius: 16))
            if !isMe { Spacer() }
        }
    }
}

// MARK: - Offer card (icon swapped)
struct OfferMessageCard: View {
    let message: Message
    let isSender: Bool
    let isSeller: Bool
    let buyerName: String
    let onAccept: () -> Void
    let onDecline: () -> Void

    var payload: OfferPayload? { OfferPayload.parse(message.body) }

    var body: some View {
        if let payload {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "tag.fill")           // was: handshake.fill
                        .font(.title3)
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isSender ? "You offered" : "\(buyerName) offered")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("HK$ \(payload.amount, specifier: "%.0f")")
                            .font(.title3.bold())
                    }
                    Spacer()
                }

                Text("for \(payload.itemTitle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()
                statusBlock(payload: payload)
            }
            .padding()
            .frame(maxWidth: 320)
            .background(Color(.tertiarySystemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.blue.opacity(0.35), lineWidth: 1)
            )
            .clipShape(.rect(cornerRadius: 14))
        }
    }

    @ViewBuilder
    func statusBlock(payload: OfferPayload) -> some View {
        switch payload.status {
        case .pending:
            if isSeller && !isSender {
                HStack(spacing: 10) {
                    Button(action: onAccept) {
                        Text("Accept")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                    Button(action: onDecline) {
                        Text("Decline")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            } else {
                Label("Waiting for seller's response", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .accepted:
            Label("Deal accepted — item marked as sold",
                  systemImage: "checkmark.seal.fill")
                .font(.caption.bold())
                .foregroundStyle(.green)
        case .declined:
            Label("Offer declined", systemImage: "xmark.circle.fill")
                .font(.caption.bold())
                .foregroundStyle(.red)
        }
    }
}
