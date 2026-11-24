//
//  HKDistrict.swift
//  PolyuSell
//
//  Created by HUAHUA on 24/11/2026.
//

import Foundation
import CoreLocation

struct HKDistrict: Identifiable, Hashable {
    let id: String
    let name: String
    let centerLat: Double
    let centerLon: Double
    let radius: Double

    var center: CLLocation {
        CLLocation(latitude: centerLat, longitude: centerLon)
    }

    static let all: [HKDistrict] = [
        // Hong Kong Island
        .init(id: "central-western", name: "Central & Western", centerLat: 22.2819, centerLon: 114.1582, radius: 3000),
        .init(id: "wan-chai",        name: "Wan Chai",           centerLat: 22.2775, centerLon: 114.1739, radius: 2500),
        .init(id: "eastern",         name: "Eastern",            centerLat: 22.2842, centerLon: 114.2245, radius: 3500),
        .init(id: "southern",        name: "Southern",           centerLat: 22.2426, centerLon: 114.1533, radius: 6000),

        // Kowloon
        .init(id: "yau-tsim-mong",   name: "Yau Tsim Mong",      centerLat: 22.3117, centerLon: 114.1699, radius: 2000),
        .init(id: "sham-shui-po",    name: "Sham Shui Po",       centerLat: 22.3307, centerLon: 114.1622, radius: 2500),
        .init(id: "kowloon-city",    name: "Kowloon City",       centerLat: 22.3280, centerLon: 114.1915, radius: 3000),
        .init(id: "wong-tai-sin",    name: "Wong Tai Sin",       centerLat: 22.3425, centerLon: 114.1953, radius: 2500),
        .init(id: "kwun-tong",       name: "Kwun Tong",          centerLat: 22.3156, centerLon: 114.2257, radius: 3000),

        // New Territories
        .init(id: "kwai-tsing",      name: "Kwai Tsing",         centerLat: 22.3561, centerLon: 114.1304, radius: 3000),
        .init(id: "tsuen-wan",       name: "Tsuen Wan",          centerLat: 22.3714, centerLon: 114.1135, radius: 3000),
        .init(id: "tuen-mun",        name: "Tuen Mun",           centerLat: 22.3908, centerLon: 113.9725, radius: 4000),
        .init(id: "yuen-long",       name: "Yuen Long",          centerLat: 22.4445, centerLon: 114.0222, radius: 5000),
        .init(id: "north",           name: "North",              centerLat: 22.4947, centerLon: 114.1381, radius: 8000),
        .init(id: "tai-po",          name: "Tai Po",             centerLat: 22.4500, centerLon: 114.1643, radius: 5000),
        .init(id: "sha-tin",         name: "Sha Tin",            centerLat: 22.3771, centerLon: 114.1974, radius: 4000),
        .init(id: "sai-kung",        name: "Sai Kung",           centerLat: 22.3814, centerLon: 114.2708, radius: 10000),
        .init(id: "islands",         name: "Islands",            centerLat: 22.2614, centerLon: 113.9427, radius: 20000)
    ]
}
