//
//  PublishSheet.swift
//  PolyuSell
//
//  Created by HUAHUA on 2/11/2026.
//

import SwiftUI
import PhotosUI
import Supabase
import UIKit

struct PublishSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(CategoryStore.self) var categoryStore
    @Environment(ItemStore.self) var itemStore
    @Environment(AuthManager.self) var authVM

    // nil → new publish, non-nil → edit mode
    let editingItem: Item?

    @State var photoItems: [PhotosPickerItem] = []
    @State var galleryDatas: [Data] = []      // photos picked via PhotosPicker
    @State var cameraDatas: [Data] = []       // photos captured via camera
    @State var existingPhotos: [ItemPhoto] = []  // server photos in edit mode

    var photoDatas: [Data] { galleryDatas + cameraDatas }

    @State var title = ""
    @State var description = ""
    @State var condition: ItemCondition = .good
    @State var price = ""
    @State var categoryId = 0                 // 0 = sentinel, resolved to "Other" in .task
    @State var subCategoryId: Int? = nil
    @State var placeName: String?
    @State var latitude: Double?
    @State var longitude: Double?
    @State var notes = ""

    @State var offerF2F = false
    @State var offerShipping = false

    @FocusState var isPriceFocuse: Bool
    @State var isAlert = false
    @State var openGallery = false
    @State var showCamera = false
    @State var isPublishing = false
    @State var err = ""

    init(editingItem: Item? = nil) {
        self.editingItem = editingItem
        _title         = State(initialValue: editingItem?.title ?? "")
        _description   = State(initialValue: editingItem?.description ?? "")
        _price         = State(initialValue: editingItem.map { String(format: "%.0f", $0.price) } ?? "")
        _condition     = State(initialValue: editingItem?.condition ?? .good)
        _categoryId    = State(initialValue: editingItem?.cId ?? 0)
        _subCategoryId = State(initialValue: editingItem?.subcategoryId)
        _offerF2F      = State(initialValue: editingItem?.fulfillment?.acceptsFaceToFace ?? false)
        _offerShipping = State(initialValue: editingItem?.fulfillment?.acceptsShipping ?? false)
        _placeName     = State(initialValue: editingItem?.fulfillment?.placeName)
        _latitude      = State(initialValue: editingItem?.fulfillment?.latitude)
        _longitude     = State(initialValue: editingItem?.fulfillment?.longitude)
        _notes         = State(initialValue: editingItem?.fulfillment?.notes ?? "")
        _existingPhotos = State(initialValue:
            editingItem?.photos.sorted(by: { $0.order < $1.order }) ?? []
        )
    }

    var isEditMode: Bool { editingItem != nil }

    var body: some View {
        NavigationStack {
            Form {
                if !err.isEmpty {
                    Section { Text(err).foregroundStyle(.red).font(.footnote) }
                }

                Section("Item Information") {
                    if existingPhotos.isEmpty && photoDatas.isEmpty {
                        Button {
                            isAlert.toggle()
                        } label: {
                            HStack {
                                Spacer()
                                ZStack {
                                    Circle().fill(.regularMaterial).frame(width: 50)
                                    Image(systemName: "plus")
                                }
                                Spacer()
                            }
                        }
                        .frame(height: 200)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            horizontalPhotosPreview
                                .padding(.vertical, 8)
                        }
                    }

                    TextField("title", text: $title)
                    TextField("description", text: $description, axis: .vertical)
                    TextField("price", text: $price).keyboardType(.numberPad)
                        .focused($isPriceFocuse)
                }

                Section("Condition") {
                    Picker("", selection: $condition) {
                        ForEach(ItemCondition.allCases, id: \.self) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                }

                Section("Category") {
                    Picker("", selection: $categoryId) {
                        ForEach(categoryStore.categories) { c in
                            Text(c.name).tag(c.id)
                        }
                    }
                    if let subs = categoryStore.subcategoriesByCategory.first(where: { $0.key == categoryId }) {
                        Picker("Sub category", selection: $subCategoryId) {
                            ForEach(Array(subs.value)) { s in
                                Text(s.name).tag(Optional(s.id))
                            }
                        }
                    }
                }

                Section("Transaction Methods") {
                    Toggle("Face to face", isOn: $offerF2F)
                    if offerF2F {
                        NavigationLink(
                            placeName ?? "Choose location",
                            destination: LocationSearchView(
                                placeName: $placeName,
                                latitude: $latitude,
                                longitude: $longitude
                            )
                        )
                    }
                    Toggle("Shipping", isOn: $offerShipping)
                }

                Section("Notes (optional)") {
                    TextField("", text: $notes, axis: .vertical)
                }
            }
            .navigationTitle(isEditMode ? "Edit Item" : "New Item")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Upload item photos", isPresented: $isAlert) {
                Button("Upload from gallery") {
                    isAlert = false
                    openGallery = true
                }
                Button("Upload from camera") {
                    isAlert = false
                    showCamera = true
                }
                Button("Cancel", role: .cancel) { isAlert = false }
            }
            .photosPicker(
                isPresented: $openGallery,
                selection: $photoItems,
                maxSelectionCount: 9,
                matching: .images
            )
            .onChange(of: photoItems) { _, newItems in
                Task {
                    var result: [Data] = []
                    for item in newItems {
                        if let data = await item.loadJPEGData() {
                            result.append(data)
                        }
                    }
                    galleryDatas = result   // only touches gallery; camera photos preserved
                }
            }
            .cameraSheet(isPresented: $showCamera) { image in
                if let data = image.resizedJPEG() {
                    cameraDatas.append(data)
                }
            }
            .task {
                if categoryId == 0 {
                    categoryId = categoryStore.otherCategoryId
                        ?? categoryStore.categoriesForBrowsing.first?.id
                        ?? 1
                }
            }
            .onChange(of: categoryId) { _, _ in
                subCategoryId = nil
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .disabled(isPublishing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isPriceFocuse {
                        Button("Done") { isPriceFocuse = false }
                    } else if isPublishing {
                        ProgressView()
                    } else {
                        Button(isEditMode ? "Save" : "Publish", role: .confirm) {
                            Task { await submit() }
                        }
                        .tint(.primary)
                    }
                }
            }
        }
    }

    // MARK: - Photos preview

    var horizontalPhotosPreview: some View {
        HStack(spacing: 8) {

            // Existing (server) photos — edit mode only
            ForEach(existingPhotos) { photo in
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
                .frame(width: 100, height: 100)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(alignment: .topTrailing) {
                    Button {
                        existingPhotos.removeAll { $0.id == photo.id }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white, .black.opacity(0.6))
                    }
                    .padding(4)
                }
            }

            // New photos (gallery + camera)
            ForEach(Array(photoDatas.enumerated()), id: \.offset) { idx, data in
                if let ui = UIImage(data: data) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 100, height: 100)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay(alignment: .topTrailing) {
                            Button {
                                removePhoto(at: idx)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.white, .black.opacity(0.6))
                            }
                            .padding(4)
                        }
                }
            }

            // Add button
            Button {
                isAlert.toggle()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(.regularMaterial)
                        .frame(width: 100, height: 100)
                    Image(systemName: "plus")
                }
            }
        }
    }

    func removePhoto(at idx: Int) {
        if idx < galleryDatas.count {
            galleryDatas.remove(at: idx)
            if idx < photoItems.count { photoItems.remove(at: idx) }
        } else {
            cameraDatas.remove(at: idx - galleryDatas.count)
        }
    }

    // MARK: - Submit

    func submit() async {
        err = ""
        guard let sellerId = authVM.currentUser?.id else { err = "Not signed in"; return }
        guard !(existingPhotos.isEmpty && photoDatas.isEmpty) else {
            err = "Please add at least one photo"; return
        }
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            err = "Title required"; return
        }
        guard let priceValue = Double(price), priceValue >= 0 else {
            err = "Invalid price"; return
        }
        guard offerF2F || offerShipping else {
            err = "Enable at least one transaction method"; return
        }
        if offerF2F {
            guard placeName != nil, latitude != nil, longitude != nil else {
                err = "Please choose a meet-up location"; return
            }
        }

        isPublishing = true
        defer { isPublishing = false }

        do {
            if let editingItem {
                let keptIds = Set(existingPhotos.map { $0.id })
                let removedIds = editingItem.photos
                    .map { $0.id }
                    .filter { !keptIds.contains($0) }

                try await itemStore.update(
                    itemId: editingItem.id,
                    title: title.trimmingCharacters(in: .whitespaces),
                    description: description,
                    price: priceValue,
                    condition: condition,
                    categoryId: categoryId,
                    subcategoryId: subCategoryId,
                    removedPhotoIds: removedIds,
                    newPhotoDatas: photoDatas,
                    offersF2F: offerF2F,
                    offersShipping: offerShipping,
                    placeName: offerF2F ? placeName : nil,
                    latitude:  offerF2F ? latitude  : nil,
                    longitude: offerF2F ? longitude : nil,
                    notes: notes
                )
            } else {
                try await itemStore.publish(
                    sellerId: sellerId,
                    title: title.trimmingCharacters(in: .whitespaces),
                    description: description,
                    price: priceValue,
                    condition: condition,
                    categoryId: categoryId,
                    subcategoryId: subCategoryId,
                    photoDatas: photoDatas,
                    offersF2F: offerF2F,
                    offersShipping: offerShipping,
                    placeName: offerF2F ? placeName : nil,
                    latitude:  offerF2F ? latitude  : nil,
                    longitude: offerF2F ? longitude : nil,
                    notes: notes
                )
            }
            dismiss()
        } catch {
            err = "\(isEditMode ? "Save" : "Publish") failed: \(error.localizedDescription)"
        }
    }
}
