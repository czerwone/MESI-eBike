//
//  LocationManager.swift
//  MESI eBike (Data Acq.)
//
//  Gère la localisation GPS en utilisant CoreLocation. Fournit des mises à jour de localisation précises en arrière-plan et déclenche l'envoi automatique des données à Turso Cloud lorsque l'enregistrement est actif. L'utitilisateur peut paramétrer la fréquence des mises à jour via un filtre de distance configurable, et le nombre de sessions d'enregistrement est suivi de manière persistante (la variable est stockée dans l'appareil mobile et n'est pas perdue lors des redémarrages).
//
//  Created by Ghislain on 26/03/2026.
//

import Foundation
import CoreLocation
import Combine

class LocationManager: NSObject, ObservableObject {
    static let shared = LocationManager()
    
    private static let recordSessionCounterKey = "recordSessionCounter"

    @Published private(set) var location: CLLocation?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    // Pas de distance minimale par défaut pour les mises à jour, mais peut être configurée par l'utilisateur
    @Published public var distanceFilterMeters: CLLocationDistance = 5.0 {
        didSet {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.manager.distanceFilter = self.distanceFilterMeters
            }
        }
    }
    @Published public var isRecording: Bool = false
    @Published public var recordSessionCounter: Int = 0

    private let manager: CLLocationManager
    private var cancellables = Set<AnyCancellable>()
    private var isLowPowerModeEnabled: Bool {
        return ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private override init() {
        manager = CLLocationManager()
        // Gestion de l'état d'autorisation de partage de la localisation
        if #available(iOS 14.0, *) {
            authorizationStatus = manager.authorizationStatus
        } else {
            authorizationStatus = CLLocationManager.authorizationStatus()
        }

        super.init()

        manager.delegate = self

        // Configuration pour des mises à jour précises adaptées à la navigation et au fitness (preset donné par Apple pour les activités de fitness)
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .fitness
        manager.distanceFilter = distanceFilterMeters

        // Permettre les mises à jour en arrière-plan pour assurer la continuité de la collecte téléphone vérouillé, dans une poche
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false

        // Observer pour les changements de mode d'économie d'énergie (Low Power Mode). L'envoi est affecté dans ce cas ci
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(powerModeDidChange(_:)),
                                               name: .NSProcessInfoPowerStateDidChange,
                                               object: nil)
        
        loadRecordSessionCounter()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // Demander l'autorisation de localisation à l'utilisateur. Force la demande jusqu'a ce que l'utilisateur accord la permissio "toujours autoriser" et permettre l'envoi de données en arrière-plan.
    func requestAuthorization() {
        let status = currentAuthorizationStatus()
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .restricted:
            manager.requestWhenInUseAuthorization()
        case .denied:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        default:
            break
        }
    }

    func startUpdatingLocation() {
        let status = currentAuthorizationStatus()
        guard status == .authorizedAlways || status == .authorizedWhenInUse else {
            requestAuthorization()
            return
        }

        if isLowPowerModeEnabled {
            startSignificantChangeMonitoringIfNeeded()
        } else {
            if CLLocationManager.significantLocationChangeMonitoringAvailable() {
                manager.startUpdatingLocation()
            } else {
                startSignificantChangeMonitoringIfNeeded()
            }
        }
    }

    func stopUpdatingLocation() {
        manager.stopUpdatingLocation()
        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            manager.stopMonitoringSignificantLocationChanges()
        }
    }

    // MARK: - Gestion de l'enregistrement des données et du compteur de sessions d'enregistrement
    
    /// Démarrer l'enregistrement : active l'envoi automatique des données à Turso Cloud et incrémente le compteur de sessions d'enregistrement
    func startRecording() {
        DispatchQueue.main.async {
            self.recordSessionCounter += 1
            self.saveRecordSessionCounter()
            self.isRecording = true
            print("🔴 Recording started - Session #\(self.recordSessionCounter)")
        }
    }
    
    /// Stop recording
    func stopRecording() {
        DispatchQueue.main.async {
            self.isRecording = false
            print("⏸ Recording stopped - Session #\(self.recordSessionCounter) ended")
        }
    }
    
    /// Reset
    func resetRecordSessionCounter() {
        DispatchQueue.main.async {
            self.recordSessionCounter = 0
            self.saveRecordSessionCounter()
            print("🔄 Session counter reset to 0")
        }
    }
    
    // MARK: - Persistence
    
    /// Charger le compteur de sessions d'enregistrement depuis UserDefaults lors de l'initialisation
    private func loadRecordSessionCounter() {
        let savedCounter = UserDefaults.standard.integer(forKey: Self.recordSessionCounterKey)
        DispatchQueue.main.async {
            self.recordSessionCounter = savedCounter
            if savedCounter > 0 {
                print("📊 Loaded persistent session counter: \(savedCounter)")
            }
        }
    }
    
    private func saveRecordSessionCounter() {
        UserDefaults.standard.set(recordSessionCounter, forKey: Self.recordSessionCounterKey)
        print("💾 Saved session counter to UserDefaults: \(recordSessionCounter)")
    }

    private func startSignificantChangeMonitoringIfNeeded() {
        guard CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        manager.startMonitoringSignificantLocationChanges()
    }

    private func currentAuthorizationStatus() -> CLAuthorizationStatus {
        if #available(iOS 14.0, *) {
            return manager.authorizationStatus
        } else {
            return CLLocationManager.authorizationStatus()
        }
    }
}

// MARK: - CLLocationManagerDelegate
extension LocationManager: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        DispatchQueue.main.async {
            self.authorizationStatus = status
        }

        if status == .authorizedAlways || status == .authorizedWhenInUse {
            startUpdatingLocation()
        }
    }

    // iOS 14+ alternative delegate
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = manager.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }
        locationManager(manager, didChangeAuthorization: status)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let newLocation = locations.last else { return }

        DispatchQueue.main.async {
            self.location = newLocation
        }

        if isRecording {
            DispatchQueue.main.async {
                DataSender.shared.sendCurrentData()
            }
        }

        NotificationCenter.default.post(name: .locationManagerDidUpdateLocation, object: self, userInfo: ["location": newLocation])
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        NotificationCenter.default.post(name: .locationManagerDidFail, object: self, userInfo: ["error": error])
    }
}

// MARK: - 
private extension LocationManager {
    @objc func powerModeDidChange(_ notification: Notification) {
        if isLowPowerModeEnabled {
            manager.stopUpdatingLocation()
            startSignificantChangeMonitoringIfNeeded()
        } else {
            if CLLocationManager.significantLocationChangeMonitoringAvailable() {
                manager.stopMonitoringSignificantLocationChanges()
            }
            manager.startUpdatingLocation()
        }
    }
}

// MARK: - Notifications
extension Notification.Name {
    static let locationManagerDidUpdateLocation = Notification.Name("LocationManagerDidUpdateLocation")
    static let locationManagerDidFail = Notification.Name("LocationManagerDidFail")
}
