import Foundation
import CoreLocation
import Observation

// MARK: - Modèle de Données
struct LocationData: Equatable {
    let coordinate: CLLocationCoordinate2D
    let altitude: CLLocationDistance
    let speed: CLLocationSpeed           // m/s, négatif si invalide
    let course: CLLocationDirection      // degrés, 0 = Nord, -1 si invalide
    let horizontalAccuracy: CLLocationAccuracy
    let verticalAccuracy: CLLocationAccuracy
    let timestamp: Date

    static func == (lhs: LocationData, rhs: LocationData) -> Bool {
        lhs.coordinate.latitude  == rhs.coordinate.latitude  &&
        lhs.coordinate.longitude == rhs.coordinate.longitude &&
        lhs.timestamp            == rhs.timestamp
    }
}

// MARK: - Location Manager
@Observable
@MainActor
class LocManager: NSObject {

    // MARK: - Propriétés observables pour SwiftUI
    var lastLocation: LocationData?
    var authorizationStatus: CLAuthorizationStatus = .notDetermined

    // MARK: - Privé
    private var locationManager: CLLocationManager!

    // MARK: - Init
    override init() {
        super.init()
        locationManager = CLLocationManager()
        locationManager.delegate = self

        // Configuration pour un usage vélo/ebike
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 5
        locationManager.activityType    = .otherNavigation
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.allowsBackgroundLocationUpdates = true

        authorizationStatus = locationManager.authorizationStatus

        // Démarrage immédiat
        start()
    }

    // MARK: - Helpers
    /// Vitesse en km/h (0 si invalide)
    var speedKmh: Double {
        guard let loc = lastLocation, loc.speed >= 0 else { return 0 }
        return loc.speed * 3.6
    }

    /// Indique si la position actuelle est fiable
    var isLocationAccurate: Bool {
        guard let loc = lastLocation else { return false }
        return loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy <= 20
    }

    // MARK: - Privé
    private func start() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.startUpdatingLocation()
            locationManager.startUpdatingHeading()
        default:
            break
        }
    }
}

// MARK: - CLLocationManagerDelegate
extension LocManager: CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        // Démarrer dès que l'autorisation est accordée
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            start()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let raw = locations.last else { return }

        self.lastLocation = LocationData(
            coordinate:         raw.coordinate,
            altitude:           raw.altitude,
            speed:              raw.speed,
            course:             raw.course,
            horizontalAccuracy: raw.horizontalAccuracy,
            verticalAccuracy:   raw.verticalAccuracy,
            timestamp:          raw.timestamp
        )
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[LocManager] Erreur : \(error.localizedDescription)")
    }
}
