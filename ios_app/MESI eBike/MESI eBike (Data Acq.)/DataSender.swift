//
//  DataSender.swift
//  MESI eBike (Data Acq.)
//
//  Gère l'envoi des données de capteurs et de localisation vers la base de données distante Turso Cloud, en utilisant une connexion 100% distante (pas de stockage local). Cette logique est contrainte par les limitiations du SDK Turso pour iOS qui ne supporte pas la réplication automatique d'une base locale vers le cloud. Par conséquent, il est nécessaire d'être connecté à Internet pour que les données soient envoyées.
// 
//  Created by Ghislain on 13/05/2026.
//

import Foundation
import Combine
import Network
import Libsql // Le SDK Swift de Turso
import CoreLocation

/// Modèle de données pour une entrée de capteurs + localisation
struct SensorData: Codable {
    let timestamp: Date
    let latitude: Double?
    let longitude: Double?
    let horizontalAccuracy: Double?
    let altitude: Double?
    let assistLevel: Int32?
    let wheelSpeed: Int32?
    let pedalSpeed: Int32?
    let pedalTorque: Int32?
    let soc: Int32?
    let instantPower: Int32?
    let range: Int32?
    let motorTemp: Int32?
    let recordSessionCounter: Int32
    
    enum CodingKeys: String, CodingKey {
        case timestamp
        case latitude, longitude
        case horizontalAccuracy = "horizontal_accuracy"
        case altitude
        case assistLevel = "assist_level"
        case wheelSpeed = "wheel_speed"
        case pedalSpeed = "pedal_speed"
        case pedalTorque = "pedal_torque"
        case soc
        case instantPower = "instant_power"
        case range
        case motorTemp = "motor_temp"
        case recordSessionCounter = "record_session_counter"
    }
}

/// DataSender : Singleton ObservableObject pour gérer l'envoi 100% remote
final class DataSender: NSObject, ObservableObject {
    static let shared = DataSender()
    
    // Published properties pour suivre l'état
    @Published private(set) var isOnline: Bool = false
    @Published private(set) var isSending: Bool = false
    
    // Configuration Turso Cloud (via le fichier Credentials)
    private let tursoURL = Credentials.shared.tursoURL
    private let tursoAuthToken = Credentials.shared.tursoAuthToken
    
    // Instance de base de données (100% remote)
    private var cloudDB: Database?
    
    // Observation de la connectivité réseau
    private var networkMonitor: NWPathMonitor?
    private var networkQueue = DispatchQueue(label: "com.mesi.network")
    private var cancellables = Set<AnyCancellable>()
    
    override init() {
        super.init()
    }
    
    /// Initialiser la base de données distante et observer la connectivité réseau
    func initialize() {
        DispatchQueue.global(qos: .background).async { [weak self] in
            guard let self = self else { return }
            
            // Initialiser la connexion cloud Turso directe
            self.initializeCloudDatabase()
            
            // Monitorer la connectivité réseau
            DispatchQueue.main.async {
                self.setupNetworkMonitoring()
            }
        }
    }
    
    /// Initialiser la connexion directe globale Turso Cloud
    private func initializeCloudDatabase() {
        do {
            // Création d'une connexion 100% distante au dessus de HTTPS.
            self.cloudDB = try Database(
                url: tursoURL,
                authToken: tursoAuthToken,
                withWebpki: true
            )
            
            // Tenter de créer la table si elle n'existe pas sur le serveur distant
            let conn = try self.cloudDB?.connect()
            try conn?.executeBatch("""
                CREATE TABLE IF NOT EXISTS data (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    timestamp TEXT NOT NULL,
                    latitude REAL,
                    longitude REAL,
                    horizontal_accuracy REAL,
                    altitude REAL,
                    assist_level INTEGER,
                    wheel_speed INTEGER,
                    pedal_speed INTEGER,
                    pedal_torque INTEGER,
                    soc INTEGER,
                    instant_power INTEGER,
                    range INTEGER,
                    motor_temp INTEGER,
                    record_session_counter INTEGER,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                );
            """)
            
            print("✓ Connexion 100% distante Turso Cloud établie")
        } catch {
            print("✗ Erreur connexion distante Turso: \(error)")
        }
    }
    
    /// Monitorer la connectivité réseau
    private func setupNetworkMonitoring() {
        let monitor = NWPathMonitor()
        self.networkMonitor = monitor
        
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                let status = (path.status == .satisfied)
                self?.isOnline = status
                if status {
                    print("🌐 Connexion réseau rétablie")
                } else {
                    print("⚠️ Connexion réseau perdue")
                }
            }
        }
        
        monitor.start(queue: networkQueue)
    }
    
    // MARK: - API Publique
    
    /// Appeler depuis ContentView ou automatiquement quand la localisation change
    func sendCurrentData() {
        guard let bleManager = BLEManager.shared as BLEManager?,
              let locationManager = LocationManager.shared as LocationManager? else {
            print("⚠️ Managers non disponibles")
            return
        }

        guard let location = locationManager.location else {
            print("⚠️ Localisation indisponible — envoi annulé")
            return
        }

        let sensorData = SensorData(
            timestamp: Date(),
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            horizontalAccuracy: location.horizontalAccuracy,
            altitude: location.altitude,
            assistLevel: bleManager.assistLevel,
            wheelSpeed: bleManager.wheelSpeed,
            pedalSpeed: bleManager.pedalSpeed,
            pedalTorque: bleManager.pedalTorque,
            soc: bleManager.soc,
            instantPower: bleManager.instantPower,
            range: bleManager.range,
            motorTemp: bleManager.motorTemp,
            recordSessionCounter: Int32(locationManager.recordSessionCounter)
        )

        sendToCloudDatabase(sensorData)
    }
    
    /// Insérer directement l'entrée dans le serveur Turso distant
    private func sendToCloudDatabase(_ data: SensorData) {
        guard isOnline else {
            print("⚠️ Pas de donnée envoyée : l'appareil n'est pas connecté à Internet.")
            return
        }
        
        DispatchQueue.main.async { self.isSending = true }
        
        DispatchQueue.global(qos: .background).async { [weak self] in
            guard let self = self, let cloudDB = self.cloudDB else {
                DispatchQueue.main.async { self?.isSending = false }
                return
            }
            
            do {
                let conn = try cloudDB.connect()
                let formatter = ISO8601DateFormatter()
                let timestampStr = formatter.string(from: data.timestamp)
                
                _ = try conn.execute("""
                    INSERT INTO data (
                        timestamp, latitude, longitude,
                        horizontal_accuracy, altitude,
                        assist_level, wheel_speed, pedal_speed, pedal_torque,
                        soc, instant_power, range, motor_temp, record_session_counter
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, [
                    timestampStr,
                    data.latitude != nil ? data.latitude! : Value.null,
                    data.longitude != nil ? data.longitude! : Value.null,
                    data.horizontalAccuracy != nil ? data.horizontalAccuracy! : Value.null,
                    data.altitude != nil ? data.altitude! : Value.null,
                    data.assistLevel != nil ? Int(data.assistLevel!) : Value.null,
                    data.wheelSpeed != nil ? Int(data.wheelSpeed!) : Value.null,
                    data.pedalSpeed != nil ? Int(data.pedalSpeed!) : Value.null,
                    data.pedalTorque != nil ? Int(data.pedalTorque!) : Value.null,
                    data.soc != nil ? Int(data.soc!) : Value.null,
                    data.instantPower != nil ? Int(data.instantPower!) : Value.null,
                    data.range != nil ? Int(data.range!) : Value.null,
                    data.motorTemp != nil ? Int(data.motorTemp!) : Value.null,
                    Int(data.recordSessionCounter)
                ])
                
                DispatchQueue.main.async {
                    self.isSending = false
                    print("✅ Donnée envoyée vers Turso Cloud : \(timestampStr)")
                }
                
            } catch {
                DispatchQueue.main.async {
                    self.isSending = false
                    print("❌ Erreur lors de l'envoi vers Turso : \(error)")
                }
            }
        }
    }
    
    /// Forcer la synchronisation manuelle - déprécié
    func forceSyncToCloud() {
        print("ℹ️ Envoi forcé vers Turso Cloud.")
    }
    
    /// Obtenir les dernières lectures (pour debuggage/monitoring)
    func getLatestReadings(limit: Int = 10, completion: @escaping ([SensorData]) -> Void) {
        guard isOnline else {
            print("⚠️ Impossible d'obtenir l'historique sans connexion internet.")
            completion([])
            return
        }
        
        DispatchQueue.global(qos: .background).async { [weak self] in
            guard let self = self, let cloudDB = self.cloudDB else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            
            do {
                let conn = try cloudDB.connect()
                let rows = try conn.query("""
                    SELECT timestamp, latitude, longitude,
                           horizontal_accuracy, altitude,
                           assist_level, wheel_speed, pedal_speed, pedal_torque,
                           soc, instant_power, range, motor_temp, record_session_counter
                    FROM sensor_readings
                    ORDER BY timestamp DESC
                    LIMIT ?
                """, [limit])
                
                var readings: [SensorData] = []
                let formatter = ISO8601DateFormatter()
                
                while let row = rows.next() {
                    let timestampStr = try row.getString(0)
                    let timestamp = formatter.date(from: timestampStr) ?? Date()
                    let latitude = try? row.getDouble(1)
                    let longitude = try? row.getDouble(2)
                    let horizontalAccuracy = try? row.getDouble(3)
                    let altitude = try? row.getDouble(4)
                    let assistLevel = try? row.getInt(5)
                    let wheelSpeed = try? row.getInt(6)
                    let pedalSpeed = try? row.getInt(7)
                    let pedalTorque = try? row.getInt(8)
                    let soc = try? row.getInt(9)
                    let instantPower = try? row.getInt(10)
                    let range = try? row.getInt(11)
                    let motorTemp = try? row.getInt(12)
                    let recordSessionCounter = try? row.getInt(13)
                    
                    let data = SensorData(
                        timestamp: timestamp,
                        latitude: latitude,
                        longitude: longitude,
                        horizontalAccuracy: horizontalAccuracy,
                        altitude: altitude,
                        assistLevel: assistLevel.map(Int32.init),
                        wheelSpeed: wheelSpeed.map(Int32.init),
                        pedalSpeed: pedalSpeed.map(Int32.init),
                        pedalTorque: pedalTorque.map(Int32.init),
                        soc: soc.map(Int32.init),
                        instantPower: instantPower.map(Int32.init),
                        range: range.map(Int32.init),
                        motorTemp: motorTemp.map(Int32.init),
                        recordSessionCounter: recordSessionCounter.map(Int32.init) ?? 0
                    )
                    readings.append(data)
                }
                
                DispatchQueue.main.async { completion(readings) }
            } catch {
                print("❌ Erreur de lecture distante: \(error)")
                DispatchQueue.main.async { completion([]) }
            }
        }
    }
}
