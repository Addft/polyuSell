//
//  ChatStore.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/11/2026.
//

import Foundation
import Supabase
import SwiftUI

@MainActor
@Observable
class ChatStore {
    
    func getOrCreateConversation(item: Item, buyerId: UUID) async throws -> Conversation {
        // 1. 先查
        let existing: [Conversation] = try await supabase
            .from("conversations")
            .select("""
                *,
                item:items(*, item_photos(*), item_fulfillment(*)),
                buyer:profiles!buyer_id(*),
                seller:profiles!seller_id(*)
            """)
            .eq("item_id", value: item.id)
            .eq("buyer_id", value: buyerId)
            .limit(1)
            .execute()
            .value
        
        if let convo = existing.first { return convo }
        
        // 2. 插入
        struct ConversationInsert: Encodable {
            let item_id: UUID
            let buyer_id: UUID
            let seller_id: UUID
        }
        let newInsert = ConversationInsert(item_id: item.id, buyer_id: buyerId, seller_id: item.sellerId)
        
        do {
            let created: Conversation = try await supabase
                .from("conversations")
                .insert(newInsert)
                .select("""
                    *,
                    item:items(*, item_photos(*), item_fulfillment(*)),
                    buyer:profiles!buyer_id(*),
                    seller:profiles!seller_id(*)
                """)
                .single()
                .execute()
                .value
            return created
        } catch let error as PostgrestError {
            // 👇 如果抛出 23505 (Unique Violation)
            if error.code == "23505" {
                // 说明并发创建了，直接再查一次返回
                let retry: [Conversation] = try await supabase
                    .from("conversations")
                    .select("""
                        *,
                        item:items(*, item_photos(*), item_fulfillment(*)),
                        buyer:profiles!buyer_id(*),
                        seller:profiles!seller_id(*)
                    """)
                    .eq("item_id", value: item.id)
                    .eq("buyer_id", value: buyerId)
                    .limit(1)
                    .execute()
                    .value
                if let convo = retry.first { return convo }
            }
            throw error
        }
    }
    
    func sendMessage(id: UUID, conversationId: UUID, senderId: UUID, body: String) async throws {
        struct MessageInsert: Encodable {
            let id: UUID
            let conversation_id: UUID
            let sender_id: UUID
            let body: String
            let message_type: String
        }
        
        let msg = MessageInsert(
            id: id,
            conversation_id: conversationId,
            sender_id: senderId,
            body: body,
            message_type: "text"
        )
        
        try await supabase.from("messages").insert(msg).execute()
        
        struct ConvoUpdate: Encodable {
            let last_message: String
            let last_message_at: Date
        }
        let update = ConvoUpdate(last_message: body, last_message_at: Date())
        
        try await supabase
            .from("conversations")
            .update(update)
            .eq("id", value: conversationId)
            .execute()
    }
    
    func fetchMessages(conversationId: UUID) async throws -> [Message] {
        let msgs: [Message] = try await supabase
            .from("messages")
            .select()
            .eq("conversation_id", value: conversationId)
            .order("created_at", ascending: true)
            .execute()
            .value
        return msgs
    }
    
    func fetchConversations(userId: UUID) async throws -> [Conversation] {
        let query = supabase
            .from("conversations")
            .select("""
                       *,
                       item:items(*, item_photos(*), item_fulfillment(*)),
                       buyer:profiles!buyer_id(*),
                       seller:profiles!seller_id(*)
                   """)
            .or("buyer_id.eq.\(userId.uuidString),seller_id.eq.\(userId.uuidString)")
            .order("last_message_at", ascending: false)
            
        let convos: [Conversation] = try await query.execute().value
        return convos
    }
    
    // MARK: - Offer / Deal

    func sendOffer(
        id: UUID,
        conversationId: UUID,
        senderId: UUID,
        amount: Double,
        itemTitle: String
    ) async throws {
        let payload = OfferPayload(amount: amount, status: .pending, itemTitle: itemTitle)

        struct MessageInsert: Encodable {
            let id: UUID
            let conversation_id: UUID
            let sender_id: UUID
            let body: String
            let message_type: String
        }

        let msg = MessageInsert(
            id: id,
            conversation_id: conversationId,
            sender_id: senderId,
            body: payload.jsonString,
            message_type: "offer"
        )

        try await supabase.from("messages").insert(msg).execute()

        // Override the trigger's last_message (which would otherwise be raw JSON)
        struct ConvoUpdate: Encodable {
            let last_message: String
            let last_message_at: Date
        }
        let update = ConvoUpdate(
            last_message: "🤝 Offer: HK$ \(Int(amount))",
            last_message_at: Date()
        )
        try await supabase
            .from("conversations")
            .update(update)
            .eq("id", value: conversationId)
            .execute()
    }

    func respondToOffer(
        message: Message,
        newStatus: OfferStatus,
        itemId: UUID
    ) async throws {
        guard var payload = OfferPayload.parse(message.body) else {
            throw NSError(domain: "Offer", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Invalid offer payload"])
        }

        // 1) On accept: mark item sold FIRST (only if still active).
        if newStatus == .accepted {
            struct ItemStatusUpdate: Encodable {
                let status: String
                let sold_at: Date
            }
            struct ItemIdRow: Decodable { let id: UUID }

            let update = ItemStatusUpdate(
                status: ItemStatus.sold.rawValue,
                sold_at: Date()
            )

            let updated: [ItemIdRow] = try await supabase
                .from("items")
                .update(update)
                .eq("id", value: itemId)
                .eq("status", value: ItemStatus.active.rawValue)
                .select("id")
                .execute()
                .value

            if updated.isEmpty {
                throw NSError(domain: "Offer", code: -2,
                              userInfo: [NSLocalizedDescriptionKey: "Item is no longer available"])
            }
        }

        // 2) Update the offer message body
        payload.status = newStatus

        struct MessageUpdate: Encodable { let body: String }
        try await supabase
            .from("messages")
            .update(MessageUpdate(body: payload.jsonString))
            .eq("id", value: message.id)
            .execute()
    }
}
