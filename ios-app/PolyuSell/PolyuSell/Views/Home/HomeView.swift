//
//  HomeView.swift
//  PolyuSell
//
//  Created by HUAHUA on 30/10/2026.
//

import SwiftUI
import Supabase
import CoreLocation
import PhotosUI

struct HomeView: View {
    @Environment(AuthManager.self) var authVM
    @Environment(ItemStore.self) var itemStore

    @State private var search = ""
    @State private var sheetPublish = false
    @State private var isSearching = false
    @State private var selectedItem: Item?
    @State private var subpage: SubPage = .recent

    // Photo Search State
    @State private var showCamera = false
    @State private var openGallery = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pendingCameraImage: UIImage?
    @State private var photoResultToken: PhotoToken?
    @State private var photoError: String?

    @State private var locationManager = LocationManager()
    @Environment(\.openURL) private var openURL

    enum SubPage: String, CaseIterable {
        case recent = "Most recently"
        case nearby
    }

    enum NearbyStatus {
        case ready, locating, denied
    }

    // MARK: - Derived state

    var nearbyStatus: NearbyStatus {
        guard subpage == .nearby else { return .ready }
        if locationManager.isDenied { return .denied }
        if locationManager.userLocation == nil { return .locating }
        return .ready
    }

    var sortedItems: [Item] {
        let base = itemStore.items
        guard subpage == .nearby, let userLoc = locationManager.userLocation else {
            return base
        }
        return base.sorted { a, b in
            let da = distanceFromUser(item: a, userLoc: userLoc)
            let db = distanceFromUser(item: b, userLoc: userLoc)
            switch (da, db) {
            case (nil, nil):    return a.createdAt > b.createdAt
            case (nil, _):      return false
            case (_, nil):      return true
            case (let x?, let y?): return x < y
            }
        }
    }

    func distanceFromUser(item: Item, userLoc: CLLocation) -> CLLocationDistance? {
        guard let lat = item.fulfillment?.latitude,
              let lon = item.fulfillment?.longitude else { return nil }
        return userLoc.distance(from: CLLocation(latitude: lat, longitude: lon))
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                searchBar
                subpageTabs
                contentArea
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Polyu Sell")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheetPublish = true } label: {
                        Image(systemName: "plus").padding(10)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SavedItemView()
                    } label: {
                        Image(systemName: "heart").padding(10)
                    }
                }
            }
            .sheet(isPresented: $sheetPublish) {
                PublishSheet()
                    .onDisappear {
                        Task {
                            try? await itemStore.fetchItems(excludeSellerId: authVM.currentUser?.id)
                        }
                    }
            }
            .fullScreenCover(isPresented: $isSearching) {
                SearchView(search: $search)
            }
            .fullScreenCover(item: $selectedItem) { item in
                ItemDetailView(item: item)
            }
            // MARK: - Photo Search Modifiers
            .fullScreenCover(item: $photoResultToken) { token in
                NavigationStack {
                    PhotoSearchResultView(queryImage: token.image)
                }
            }
            .cameraSheet(
                isPresented: $showCamera,
                onCapture: { img in
                    pendingCameraImage = img
                },
                onDismiss: {
                    if let img = pendingCameraImage {
                        pendingCameraImage = nil
                        photoResultToken = PhotoToken(image: img)
                    }
                }
            )
            .photosPicker(
                isPresented: $openGallery,
                selection: $photoItem,
                matching: .images
            )
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task { await loadPhoto(newItem) }
            }
            .alert("Photo search error",
                   isPresented: Binding(
                    get: { photoError != nil },
                    set: { if !$0 { photoError = nil } }
                   )) {
                Button("OK") { photoError = nil }
            } message: {
                Text(photoError ?? "")
            }
            // MARK: - Data Loading
            .task {
                do {
                    try await itemStore.fetchItems(excludeSellerId: authVM.currentUser?.id)
                    if let userId = authVM.currentUser?.id {
                        try await itemStore.fetchSavedItems(userId: userId)
                    }
                } catch {
                    print("fetch items failed: \(error.localizedDescription)")
                }
            }
            .onChange(of: subpage) { _, newPage in
                if newPage == .nearby {
                    startNearbyFlow()
                }
            }
        }
    }

    // MARK: - Sub-views

    private var searchBar: some View {
        HStack(spacing: 8) {
            // Search Field Button
            Button {
                isSearching = true
            } label: {
                HStack {
                    Image(systemName: "magnifyingglass")
                    Text(search.isEmpty ? "search" : search)
                        .foregroundColor(search.isEmpty ? .secondary : .primary)
                    Spacer()
                }
                .padding()
                .background(.thinMaterial, in: .capsule)
            }
            .buttonStyle(.plain)

            // Camera Button
            Button {
                showCamera = true
            } label: {
                Image(systemName: "camera")
                    .padding()
                    .background(.thinMaterial, in: .circle)
            }
            .contextMenu {
                Button {
                    openGallery = true
                } label: {
                    Label("Choose from Library", systemImage: "photo.on.rectangle")
                }
            }
        }
        .padding()
    }

    private var subpageTabs: some View {
        HStack {
            ForEach(SubPage.allCases, id: \.self) { page in
                Spacer()
                Button {
                    withAnimation { subpage = page }
                } label: {
                    VStack {
                        Text(page.rawValue.capitalized)
                            .foregroundStyle(subpage == page ? .accent : .secondary)
                        Capsule()
                            .fill(subpage == page ? .accent : .clear)
                            .frame(height: 2)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.bottom, -10)
    }

    @ViewBuilder
    private var contentArea: some View {
        if itemStore.isLoading {
            ProgressView().padding(.top, 60)
        } else if nearbyStatus == .denied {
            deniedView
        } else if nearbyStatus == .locating {
            locatingView
        } else if sortedItems.isEmpty {
            emptyView
        } else {
            itemsGrid
        }
    }

    private var itemsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(), count: 2)) {
            ForEach(sortedItems) { item in
                ItemCard(item: item)
                    .onTapGesture { selectedItem = item }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 20)
        .background(
            LinearGradient(
                colors: [.secondary.opacity(0.2), .secondary.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipped()
    }

    private var emptyView: some View {
        Group {
            if subpage == .nearby {
                ContentUnavailableView(
                    "No items nearby",
                    systemImage: "map",
                    description: Text("No listings with a face-to-face location yet. Try the Most Recently tab.")
                )
            } else {
                ContentUnavailableView(
                    "No items yet",
                    systemImage: "shippingbox",
                    description: Text("Be the first to list something on PolyuSell.")
                )
            }
        }
        .padding(.top, 40)
    }

    private var deniedView: some View {
        ContentUnavailableView {
            Label("Location access needed", systemImage: "location.slash")
        } description: {
            Text("Enable location access in Settings to sort items by distance.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 40)
    }

    private var locatingView: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Getting your location…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 60)
    }

    // MARK: - Nearby permission flow

    func startNearbyFlow() {
        if locationManager.isNotDetermined {
            locationManager.requestPermission()
        } else if locationManager.isAuthorized && locationManager.userLocation == nil {
            locationManager.requestLocation()
        }
    }

    // MARK: - Photo loading logic (Copied from SearchView)
    
    private func loadPhoto(_ item: PhotosPickerItem) async {
        defer {
            Task { @MainActor in photoItem = nil }
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                photoError = "Couldn't load this photo. Try a different one."
                return
            }
            guard let img = UIImage(data: data) else {
                photoError = "Unsupported image format."
                return
            }
            try? await Task.sleep(for: .milliseconds(300))
            photoResultToken = PhotoToken(image: img)
        } catch {
            photoError = error.localizedDescription
        }
    }
}

// MARK: - Saved items
struct SavedItemView: View {
    @Environment(ItemStore.self) var itemStore
    @State var selectedItem: Item?

    var savedItems: [Item] {
        itemStore.items.filter { itemStore.savedItemIds.contains($0.id) }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(), count: 2)) {
                ForEach(savedItems) { item in
                    ItemCard(item: item)
                        .onTapGesture { selectedItem = item }
                }
            }
        }
        .navigationTitle("My likes")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $selectedItem) { item in
            ItemDetailView(item: item)
        }
    }
}
