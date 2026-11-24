//
//  ItemInsert.swift
//  PolyuSell
//
//  Created by HUAHUA on 12/11/2026.
//


import Foundation
import Supabase
import SwiftUI


struct ItemInsert: Encodable {
    let sellerId: UUID
    let cId: Int
    let subcategoryId: Int?
    let title: String
    let description: String?
    let price: Double
    let status: String
    let condition: String

    enum CodingKeys: String, CodingKey {
        case sellerId      = "seller_id"
        case cId           = "c_id"
        case subcategoryId = "subcategory_id"
        case title, description, price, status, condition
    }
}

struct ItemPhotoInsert: Encodable {
    let itemId: UUID
    let storagePath: String
    let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case itemId      = "item_id"
        case storagePath = "storage_path"
        case sortOrder   = "sort_order"
    }
}

struct ItemFulfillmentInsert: Encodable {
    let itemId: UUID
    let method: [String]
    let placeName: String?
    let latitude: Double?
    let longitude: Double?
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id"
        case method, latitude, longitude, notes
        case placeName = "place_name"
    }
}


struct IDRow: Decodable {
    let id: UUID
}


@MainActor
@Observable
class ItemStore {
    var items: [Item] = []
    var savedItemIds: Set<UUID> = []
    
    var isLoading = false
    
    
    func publish(
        sellerId: UUID,
        title: String,
        description: String,
        price: Double,
        condition: ItemCondition,
        categoryId: Int,
        subcategoryId: Int?,
        photoDatas: [Data],
        offersF2F: Bool,
        offersShipping: Bool,
        placeName: String?,
        latitude: Double?,
        longitude: Double?,
        notes: String
    ) async throws {
        
        let newItem = ItemInsert(
            sellerId: sellerId,
            cId: categoryId,
            subcategoryId: subcategoryId,
            title: title,
            description: description.isEmpty ? nil : description,
            price: price,
            status: ItemStatus.active.rawValue,
            condition: condition.rawValue
        )
        
        let inserted: IDRow = try await supabase
            .from("items")
            .insert(newItem)
            .select("id")
            .single()
            .execute()
            .value
        
        let itemId = inserted.id
        
        do {
            for (index, data) in photoDatas.enumerated() {
                let path = "\(itemId.uuidString)/\(index).jpeg"
                
                //upload to storage
                try await supabase.storage
                    .from("item-photos")
                    .upload(path, data: data, options: FileOptions(contentType: "image/jpeg", upsert: true))
                
                // write data
                let photoRecord = ItemPhotoInsert(
                    itemId: itemId,
                    storagePath: path,
                    sortOrder: index
                )
                try await supabase
                    .from("item_photos")
                    .insert(photoRecord)
                    .execute()
            }
            
            // insert item_fulfillment
            var methods: Set<FulfillmentMethod> = []
            if offersF2F      { methods.insert(.f2f) }
            if offersShipping { methods.insert(.shipping) }
            
            let methodStrings = methods.map { $0.rawValue }
            
            let fulfillmentRecord = ItemFulfillmentInsert(
                itemId: itemId,
                method: methodStrings,
                placeName: offersF2F ? placeName : nil,
                latitude: offersF2F ? latitude : nil,
                longitude: offersF2F ? longitude : nil,
                notes: notes.isEmpty ? nil : notes
            )
            
            try await supabase
                .from("item_fulfillment")
                .insert(fulfillmentRecord)
                .execute()
            
        } catch {
            _ = try? await supabase
                .from("items")
                .delete()
                .eq("id", value: itemId)
                .execute()
            throw error
        }
    }
    
    func fetchItems(
        search: String? = nil,
        categoryId: Int? = nil,
        subcategoryId: Int? = nil,
        excludeSellerId: UUID? = nil        // NEW
    ) async throws {
        isLoading = true
        defer { isLoading = false }

        var query = supabase
            .from("items")
            .select("""
                *,
                item_photos(*),
                seller:profiles(*),
                item_fulfillment(*)
            """)
            .eq("status", value: ItemStatus.active.rawValue)

        if let excludeSellerId {
            query = query.neq("seller_id", value: excludeSellerId)   // NEW
        }

        if let categoryId {
            query = query.eq("c_id", value: categoryId)
        }
        if let subcategoryId {
            query = query.eq("subcategory_id", value: subcategoryId)
        }
        if let search, !search.trimmingCharacters(in: .whitespaces).isEmpty {
            let s = search.trimmingCharacters(in: .whitespaces)
            query = query.or("title.ilike.%\(s)%,description.ilike.%\(s)%")
        }

        self.items = try await query
            .order("created_at", ascending: false)
            .execute()
            .value
    }
    
    func fetchItemsBySeller(sellerId: UUID) async throws -> [Item] {
        let items: [Item] = try await supabase
            .from("items")
            .select("""
                *,
                item_photos(*),
                seller:profiles(*),
                item_fulfillment(*)
            """)
            .eq("seller_id", value: sellerId)
            .eq("status", value: ItemStatus.active.rawValue)   // storefront: only active
            .order("created_at", ascending: false)
            .execute()
            .value
        return items
    }
    
    func fetchSavedItems(userId: UUID) async throws {
        struct SavedRow: Decodable { let item_id: UUID }
        
        let rows: [SavedRow] = try await supabase
            .from("saved_items")
            .select("item_id")
            .eq("user_id", value: userId)
            .execute()
            .value
        
        self.savedItemIds = Set(rows.map { $0.item_id })
    }

    func toggleSave(itemId: UUID, userId: UUID) async throws {
        let isSaved = savedItemIds.contains(itemId)
        if isSaved {
            savedItemIds.remove(itemId)
        } else {
            savedItemIds.insert(itemId)
        }
        
        do {
            if isSaved {
                // remove likes
                try await supabase
                    .from("saved_items")
                    .delete()
                    .eq("user_id", value: userId)
                    .eq("item_id", value: itemId)
                    .execute()
            } else {
                // add likes
                struct SavedInsert: Encodable {
                    let user_id: UUID
                    let item_id: UUID
                }
                let newRecord = SavedInsert(user_id: userId, item_id: itemId)
                try await supabase
                    .from("saved_items")
                    .insert(newRecord)
                    .execute()
            }
        } catch {
            if isSaved {
                savedItemIds.insert(itemId)
            } else {
                savedItemIds.remove(itemId)
            }
            throw error
        }
    }

    func fetchReviews(sellerId: UUID) async throws -> [Review] {
        let reviews: [Review] = try await supabase
            .from("reviews")
            .select("*, reviewer:profiles!reviewer_id(*)")   // ← !reviewer_id added
            .eq("seller_id", value: sellerId)
            .order("created_at", ascending: false)
            .execute()
            .value
        return reviews
    }
    
    // MARK: - Fetch single item (used by ItemDetailView after edit)
    func fetchItem(id: UUID) async throws -> Item? {
        let rows: [Item] = try await supabase
            .from("items")
            .select("""
                *,
                item_photos(*),
                seller:profiles(*),
                item_fulfillment(*)
            """)
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    // MARK: - Update published item (edit mode)
    func update(
        itemId: UUID,
        title: String,
        description: String,
        price: Double,
        condition: ItemCondition,
        categoryId: Int,
        subcategoryId: Int?,
        removedPhotoIds: [UUID],
        newPhotoDatas: [Data],
        offersF2F: Bool,
        offersShipping: Bool,
        placeName: String?,
        latitude: Double?,
        longitude: Double?,
        notes: String
    ) async throws {

        // 1) Update the item row
        struct ItemUpdate: Encodable {
            let title: String
            let description: String?
            let price: Double
            let condition: String
            let cId: Int
            let subcategoryId: Int?

            enum CodingKeys: String, CodingKey {
                case title, description, price, condition
                case cId           = "c_id"
                case subcategoryId = "subcategory_id"
            }
        }

        let update = ItemUpdate(
            title: title,
            description: description.isEmpty ? nil : description,
            price: price,
            condition: condition.rawValue,
            cId: categoryId,
            subcategoryId: subcategoryId
        )

        try await supabase
            .from("items")
            .update(update)
            .eq("id", value: itemId)
            .execute()

        // 2) Delete removed photos from Storage + DB
        if !removedPhotoIds.isEmpty {
            struct PhotoRow: Decodable {
                let id: UUID
                let storage_path: String
            }
            let rows: [PhotoRow] = try await supabase
                .from("item_photos")
                .select("id, storage_path")
                .in("id", values: removedPhotoIds.map { $0.uuidString })
                .execute()
                .value

            let paths = rows.map { $0.storage_path }
            if !paths.isEmpty {
                try? await supabase.storage
                    .from("item-photos")
                    .remove(paths: paths)
            }

            try await supabase
                .from("item_photos")
                .delete()
                .in("id", values: removedPhotoIds.map { $0.uuidString })
                .execute()
        }

        // 3) Upload new photos (UUID path avoids collisions with kept photos)
        if !newPhotoDatas.isEmpty {
            struct MaxRow: Decodable { let sort_order: Int }
            let maxRows: [MaxRow] = try await supabase
                .from("item_photos")
                .select("sort_order")
                .eq("item_id", value: itemId)
                .order("sort_order", ascending: false)
                .limit(1)
                .execute()
                .value
            let startIndex = (maxRows.first?.sort_order ?? -1) + 1

            for (i, data) in newPhotoDatas.enumerated() {
                let path = "\(itemId.uuidString)/\(UUID().uuidString).jpeg"
                try await supabase.storage
                    .from("item-photos")
                    .upload(path, data: data,
                            options: FileOptions(contentType: "image/jpeg", upsert: true))

                let record = ItemPhotoInsert(
                    itemId: itemId,
                    storagePath: path,
                    sortOrder: startIndex + i
                )
                try await supabase
                    .from("item_photos")
                    .insert(record)
                    .execute()
            }
        }

        // 4) Upsert fulfillment (item_id is PK)
        var methods: Set<FulfillmentMethod> = []
        if offersF2F      { methods.insert(.f2f) }
        if offersShipping { methods.insert(.shipping) }
        let methodStrings = methods.map { $0.rawValue }

        struct FulfillmentUpsert: Encodable {
            let itemId: UUID
            let method: [String]
            let placeName: String?
            let latitude: Double?
            let longitude: Double?
            let notes: String?

            enum CodingKeys: String, CodingKey {
                case itemId = "item_id"
                case method, latitude, longitude, notes
                case placeName = "place_name"
            }
        }

        let fulfillment = FulfillmentUpsert(
            itemId: itemId,
            method: methodStrings,
            placeName: offersF2F ? placeName : nil,
            latitude:  offersF2F ? latitude  : nil,
            longitude: offersF2F ? longitude : nil,
            notes: notes.isEmpty ? nil : notes
        )

        try await supabase
            .from("item_fulfillment")
            .upsert(fulfillment, onConflict: "item_id")
            .execute()
    }
    
    func hasReviewed(itemId: UUID, reviewerId: UUID) async throws -> Bool {
        struct ReviewIdRow: Decodable { let id: UUID }
        let rows: [ReviewIdRow] = try await supabase
            .from("reviews")
            .select("id")
            .eq("item_id", value: itemId)
            .eq("reviewer_id", value: reviewerId)
            .limit(1)
            .execute()
            .value
        return !rows.isEmpty
    }

    func submitReview(
        itemId: UUID,
        sellerId: UUID,
        reviewerId: UUID,
        rating: Int,
        comment: String
    ) async throws {
        struct ReviewInsert: Encodable {
            let item_id: UUID
            let seller_id: UUID
            let reviewer_id: UUID
            let rating: Int
            let comment: String?
        }
        let insert = ReviewInsert(
            item_id: itemId,
            seller_id: sellerId,
            reviewer_id: reviewerId,
            rating: rating,
            comment: comment.isEmpty ? nil : comment
        )
        try await supabase.from("reviews").insert(insert).execute()
    }
    
    func markAsSold(itemId: UUID) async throws -> Item {
        struct ItemUpdate: Encodable {
            let status: String
            let sold_at: Date
        }
        let payload = ItemUpdate(status: ItemStatus.sold.rawValue, sold_at: Date())

        try await supabase
            .from("items")
            .update(payload)
            .eq("id", value: itemId)
            .execute()

        guard let updated = try await fetchItem(id: itemId) else {
            throw NSError(
                domain: "ItemStore", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to refresh item after marking sold"]
            )
        }
        return updated
    }
    
    func fetchMyItems(sellerId: UUID) async throws -> [Item] {
        let items: [Item] = try await supabase
            .from("items")
            .select("""
                *,
                item_photos(*),
                seller:profiles(*),
                item_fulfillment(*)
            """)
            .eq("seller_id", value: sellerId)
            .neq("status", value: ItemStatus.deleted.rawValue)   // exclude deleted; keep active + sold + draft
            .order("created_at", ascending: false)
            .execute()
            .value
        return items
    }
    
    // MARK: - Nomic semantic search

    struct SemanticMatch: Decodable {
        let item_id: UUID
        let similarity: Double
    }

    private struct SemanticSearchResponse: Decodable {
        let results: [SemanticMatch]
    }

    private func searchViaNomic(body: [String: String]) async throws -> [Item] {
        // 1. Call Edge Function and decode directly into SemanticSearchResponse
        // (Notice we do NOT use `response.data` — we use the generic `Decodable` return type)
        let decoded: SemanticSearchResponse = try await supabase.functions.invoke(
            "search-items",
            options: FunctionInvokeOptions(body: body)
        )
        
        let ids = decoded.results.map { $0.item_id }
        guard !ids.isEmpty else { return [] }

        // 2. Check local cache first
        var byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        
        // 3. Find which IDs are missing (e.g., your own items, or older items)
        let missingIds = ids.filter { byId[$0] == nil }
        
        // 4. Fetch missing items from the database
        if !missingIds.isEmpty {
            let fetched: [Item] = try await supabase
                .from("items")
                .select("""
                    *,
                    item_photos(*),
                    seller:profiles(*),
                    item_fulfillment(*)
                """)
                .in("id", values: missingIds.map { $0.uuidString })
                .execute()
                .value
                
            for item in fetched {
                byId[item.id] = item
            }
        }
        
        // 5. Return in the exact order the RPC ranked them
        return ids.compactMap { byId[$0] }
    }

    /// Text → semantic search. Falls back to client-side substring if the
    /// Edge Function fails (offline, missing key, etc.).
    func semanticSearch(query: String) async -> [Item] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        do {
            let results = try await searchViaNomic(body: ["query": trimmed])
            if !results.isEmpty { return results }
        } catch {
            print("Nomic text search failed, falling back:", error)
        }

        // Basic fallback: username → title → description
        let q = trimmed.lowercased()
        return items
            .filter {
                $0.seller?.username.lowercased().contains(q) == true
                || $0.title.lowercased().contains(q)
                || ($0.description ?? "").lowercased().contains(q)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Image → semantic search (camera / gallery).
    /// Encoding runs off the main thread to avoid blocking the UI on large captures.
    func semanticSearch(image: UIImage) async throws -> [Item] {
        let base64: String = try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let data = image.resizedJPEG(maxSide: 1024, quality: 0.8) else {
                    cont.resume(returning: "")
                    return
                }
                cont.resume(returning: data.base64EncodedString())
            }
        }

        guard !base64.isEmpty else { return [] }
        return try await searchViaNomic(body: ["image_base64": base64])
    }
}
