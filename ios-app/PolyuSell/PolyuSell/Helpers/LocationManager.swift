//
//  LocationManager.swift
//  PolyuSell
//
//  Created by HUAHUA on 24/11/2026.
//
//

import Foundation
import CoreLocation
import Observation

@Observable
final class LocationManager: NSObject {

    private let manager = CLLocationManager()

    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var userLocation: CLLocation?
    var errorMessage: String?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = manager.authorizationStatus
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }
    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }
    var isNotDetermined: Bool {
        authorizationStatus == .notDetermined
    }

    /// Shows the system permission dialog (only effective when status == .notDetermined)
    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    /// Requests a single location fix. Safe to call repeatedly.
    func requestLocation() {
        guard isAuthorized else { return }
        manager.requestLocation()
    }
}

extension LocationManager: CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        // If the user just granted permission, immediately try to get a location
        if isAuthorized && userLocation == nil {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        userLocation = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // `kCLErrorLocationUnknown` is transient — ignore it
        if (error as? CLError)?.code == .locationUnknown { return }
        errorMessage = error.localizedDescription
    }
}
