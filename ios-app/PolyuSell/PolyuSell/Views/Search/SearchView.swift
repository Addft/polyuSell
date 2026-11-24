//
//  SearchView.swift
//  PolyuSell
//
//  Created by HUAHUA on 24/11/2026.
//

import SwiftUI
import PhotosUI

struct PhotoToken: Hashable, Identifiable {
    let id: UUID
    let image: UIImage

    init(image: UIImage) {
        self.id = UUID()
        self.image = image
    }

    static func == (lhs: PhotoToken, rhs: PhotoToken) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct SearchView: View {
    @Environment(\.dismiss) var dismiss
    @Binding var search: String
    @FocusState var isfocus: Bool

    @State private var historyStore = SearchHistoryStore()
    @State private var path = NavigationPath()

    // Photo search
    @State private var showCamera = false
    @State private var openGallery = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pendingCameraImage: UIImage?
    @State private var photoError: String?

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                searchBar.padding()

                if search.trimmingCharacters(in: .whitespaces).isEmpty {
                    if historyStore.items.isEmpty { emptyHistory } else { historyList }
                } else {
                    Spacer()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: String.self) { q in
                SearchResultView(query: q)
            }
            .navigationDestination(for: PhotoToken.self) { token in
                PhotoSearchResultView(queryImage: token.image)
            }
            .cameraSheet(
                isPresented: $showCamera,
                onCapture: { img in
                    print("🟢 [SearchView] camera captured")
                    pendingCameraImage = img
                },
                onDismiss: {
                    if let img = pendingCameraImage {
                        pendingCameraImage = nil
                        print("🟢 [SearchView] camera dismissed — pushing")
                        pushPhoto(img)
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
        }
        .onDisappear{
            search = ""
        }
    }

    // MARK: - Photo paths

    private func pushPhoto(_ img: UIImage) {
        print("🟢 [SearchView] pushing photo result")
        path.append(PhotoToken(image: img))
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        print("🟢 [SearchView] loadTransferable started")
        defer {
            // Reset so picking the same asset again re-fires onChange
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
            print("🟢 [SearchView] image decoded — waiting for sheet dismissal")
            try? await Task.sleep(for: .milliseconds(300))
            pushPhoto(img)
        } catch {
            photoError = error.localizedDescription
        }
    }

    // MARK: - Search bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").padding(10)
            }

            HStack {
                Image(systemName: "magnifyingglass")
                TextField("search", text: $search)
                    .focused($isfocus)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit { submit(search) }

                if !search.isEmpty {
                    Button {
                        search = ""
                        isfocus = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .background(.thinMaterial, in: .capsule)

            Button {
                isfocus = false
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
        .onAppear { isfocus = true }
    }

    // MARK: - History

    private var historyList: some View {
        List {
            Section {
                ForEach(historyStore.items, id: \.self) { term in
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(.secondary)
                        Text(term)
                        Spacer()
                        Button {
                            historyStore.remove(term)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.borderless)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        search = term
                        submit(term)
                    }
                }
                .onDelete { historyStore.remove(atOffsets: $0) }
            } header: {
                HStack {
                    Text("Recent Searches")
                    Spacer()
                    Button("Clear") { historyStore.clear() }
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .listStyle(.plain)
    }

    private var emptyHistory: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text("Search for items, sellers, or keywords")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        historyStore.add(trimmed)
        isfocus = false
        path.append(trimmed)
    }
}
