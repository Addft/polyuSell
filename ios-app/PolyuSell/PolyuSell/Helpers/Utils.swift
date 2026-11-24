//
//  ViewModel.swift
//  PolyuSell
//
//  Created by HUAHUA on 16/10/2026.
//

import Foundation
import Supabase
import SwiftUI
import PhotosUI

enum SupabaseConfig {
    static let client: SupabaseClient = {
        guard let filePath = Bundle.main.path(forResource: "Supabase", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: filePath),
              let supabaseURL = plist["SUPABASE_URL"] as? String,
              let supabaseKey = plist["SUPABASE_ANON_KEY"] as? String else {
            fatalError("Could not load Supabase configuration from plist.")
        }
        
        guard
            let url = Bundle.main.url(forResource: "Supabase", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let dict = try? PropertyListSerialization.propertyList(
                from: data, format: nil
            ) as? [String: Any],
            let urlString = dict["SUPABASE_URL"] as? String,
            let supabaseURL = URL(string: urlString),
            let anonKey = dict["SUPABASE_ANON_KEY"] as? String
        else {
            fatalError("Missing or invalid Supabase.plist. Check the file is added to the app target.")
        }
        
        return SupabaseClient(supabaseURL: supabaseURL, supabaseKey: anonKey)
    }()
}

let supabase = SupabaseConfig.client


// MARK: - Image helpers

extension UIImage {
    func resizedJPEG(maxSide: CGFloat = 1600, quality: CGFloat = 0.8) -> Data? {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxSide / longest)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}

extension PhotosPickerItem {
    func loadJPEGData(maxSide: CGFloat = 1600, quality: CGFloat = 0.8) async -> Data? {
        guard
            let raw = try? await loadTransferable(type: Data.self),
            let ui  = UIImage(data: raw)
        else { return nil }
        return ui.resizedJPEG(maxSide: maxSide, quality: quality)
    }
}
