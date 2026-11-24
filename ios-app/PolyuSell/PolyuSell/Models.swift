//
//  Models.swift
//  PolyuSell
//
//  Created by HUAHUA on 15/10/2026.
//

import Foundation
enum ItemStatus: String, CaseIterable, Codable, Hashable{
    case sold, draft, deleted, active
}
enum ItemCondition: String, CaseIterable, Codable, Hashable{
    case good, used, fair
    case new = "Brand New"
    case likeNew = "Like New"
}
struct Profile: Codable, Identifiable, Hashable{
    let id: UUID
    var email: String
    var username: String
    var name: String
    var avatarUrl: String?
    var bio: String
    var averageRating: Double?
    var ratingCount: Int?
    var updatedAt: Date?
    enum CodingKeys: String, CodingKey {
        case id, email, username, name, bio
        case avatarUrl     = "avatar_url"
        case averageRating = "average_rating"
        case ratingCount   = "rating_count"
        case updatedAt     = "updated_at"
    }
}

struct Category: Codable,Identifiable{
    let id: Int
    var name: String
    var slug: String
}
struct Subcategory: Codable, Identifiable {
    let id: Int
    let categoryId: Int
    var name: String
    var slug: String
    var icon: String
    
    enum CodingKeys: String, CodingKey {
        case id, name, slug, icon
        case categoryId = "category_id"
    }
}
struct Item: Codable, Identifiable, Hashable{
    let id: UUID
    let sellerId: UUID
    var createdAt: Date
    var updatedAt: Date
    var soldAt: Date?
    var cId: Int
    var subcategoryId: Int?
    var title: String
    var description: String?
    var photos: [ItemPhoto]
    var price: Double
    var status: ItemStatus
    var condition: ItemCondition
    var fulfillment: ItemFulfillment?
    var seller: Profile?
    
    enum CodingKeys: String, CodingKey {
        case id, title, description, price, status, condition, seller
        case sellerId      = "seller_id"
        case createdAt     = "created_at"
        case updatedAt     = "updated_at"
        case soldAt        = "sold_at"
        case cId           = "c_id"
        case subcategoryId = "subcategory_id"
        case photos        = "item_photos"
        case fulfillment   = "item_fulfillment"
    }
}
struct ItemPhoto: Codable, Identifiable, Hashable{
    let id: UUID
    let itemId: UUID
    var storagePath: String
    var order: Int
    
    enum CodingKeys: String, CodingKey {
        case id
        case itemId = "item_id"
        case storagePath = "storage_path"
        case order = "sort_order"
    }
}
enum FulfillmentMethod: String, Codable, CaseIterable {
    case f2f = "F2F"
    case shipping = "Shipping"
}

struct ItemFulfillment: Codable, Hashable {
    var method: Set<FulfillmentMethod>
    var acceptsFaceToFace: Bool {
        method.contains(.f2f)
    }
    
    var acceptsShipping: Bool {
        method.contains(.shipping)
    }
    
    var placeName: String?
    var latitude: Double?
    var longitude: Double?
    var notes: String?
    
    enum CodingKeys: String, CodingKey {
        case method, latitude, longitude, notes
        case placeName = "place_name"
    }
}

struct Conversation: Codable, Identifiable, Hashable {
    let id: UUID
    let itemId: UUID
    let buyerId: UUID
    let sellerId: UUID
    var lastMessageAt: Date
    var lastMessage: String?
    var item: Item?
    var buyer: Profile?
    var seller: Profile?

    enum CodingKeys: String, CodingKey {
        case id, item, buyer, seller
        case itemId        = "item_id"
        case buyerId       = "buyer_id"
        case sellerId      = "seller_id"
        case lastMessageAt = "last_message_at"
        case lastMessage   = "last_message"
    }
}

struct Message: Codable, Identifiable {
    let id: UUID
    let conversationId: UUID
    let senderId: UUID
    var createdAt: Date
    var body: String?
    var imageUrl: String?
    var messageType: String
    var readAt: Date?
    
    enum CodingKeys: String, CodingKey {
        case id, body
        case conversationId = "conversation_id"
        case senderId       = "sender_id"
        case createdAt      = "created_at"
        case imageUrl       = "image_url"
        case messageType    = "message_type"
        case readAt         = "read_at"
    }
}

struct Review: Codable, Identifiable {
    let id: UUID
    let itemId: UUID?
    let reviewerId: UUID
    let sellerId: UUID
    var createdAt: Date
    var rating: Int
    var comment: String?
    
    var reviewer: Profile?
    
    enum CodingKeys: String, CodingKey {
        case id, rating, comment, reviewer
        case itemId     = "item_id"
        case reviewerId = "reviewer_id"
        case sellerId   = "seller_id"
        case createdAt  = "created_at"
    }
}

enum OfferStatus: String, Codable, Hashable {
    case pending, accepted, declined
}

struct OfferPayload: Codable, Hashable {
    var amount: Double
    var status: OfferStatus
    var itemTitle: String

    var jsonString: String {
        guard let data = try? JSONEncoder().encode(self),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    static func parse(_ body: String?) -> OfferPayload? {
        guard let body, let data = body.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(OfferPayload.self, from: data)
    }
}
