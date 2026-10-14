// swift
//
//  BLEManager.swift
//  MESI eBike (Data Acq.)
//  
//  Ce fichier implémente la classe BLEManager, qui gère la connexion Bluetooth Low Energy (BLE) avec le module de communication du vélo.
//
//  Created by Ghislain on 26/03/2026.
//

import Foundation
import CoreBluetooth
import Combine

final class BLEManager: NSObject, ObservableObject {
    static let shared = BLEManager()

    // Variables publiées pour les données reçues du vélo
    @Published private(set) var assistLevel: Int32?
    @Published private(set) var wheelSpeed: Int32?
    @Published private(set) var pedalSpeed: Int32?
    @Published private(set) var pedalTorque: Int32?
    @Published private(set) var soc: Int32?
    @Published private(set) var instantPower: Int32?
    @Published private(set) var range: Int32?
    @Published private(set) var motorTemp: Int32?

    // Variables publiées pour l'état de la connexion
    @Published public private(set) var isConnecting: Bool = false
    @Published public private(set) var isConnected: Bool = false

    var onAssistLevel: ((Int32) -> Void)?
    var onWheelSpeed: ((Int32) -> Void)?
    var onPedalSpeed: ((Int32) -> Void)?
    var onPedalTorque: ((Int32) -> Void)?
    var onSoc: ((Int32) -> Void)?
    var onInstantPower: ((Int32) -> Void)?
    var onRange: ((Int32) -> Void)?
    var onMotorTemp: ((Int32) -> Void)?

    // Activation ou désactivation de la connexion BLE. Lorsque désactivée, arrête le scan et déconnecte si nécessaire.
    var connectionEnabled: Bool = false {
        didSet {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if self.connectionEnabled {
                    if self.central.state == .poweredOn {
                        self.startScanning()
                    }
                } else {
                    self.stopScanning()
                    if let p = self.peripheral {
                        self.central.cancelPeripheralConnection(p)
                        self.peripheral = nil
                    }
                    // update connection flags when explicitly disabled
                    self.isConnecting = false
                    self.isConnected = false
                }
            }
        }
    }

    // Liste des UUIDs pour le service et les caractéristiques BLE, correspondant aux données du vélo.
    // On pourrait s'en passer, mais pour l'instant ils proviennent du code source de l'ESP32. C'est plus sur ainsi
    private let serviceUUID = CBUUID(string: "70d3c27d-e4ee-43e2-8f27-14f9886e3bcc") // SERVICE_UUID
    private let assistLevelUUID = CBUUID(string: "a2f4b901-39ef-4072-a51f-249fd58cb358") // CHARAC_ASSIST_LEVEL_UUID
    private let wheelSpeedUUID = CBUUID(string: "d20f8a3d-ee3d-4eac-b3b8-335d81638154") // CHARAC_WHEEL_SPEED_UUID
    private let pedalSpeedUUID = CBUUID(string: "f45797a6-cd91-4794-8a8b-f8ba535b25db") // CHARAC_PEDAL_SPEED_UUID
    private let pedalTorqueUUID = CBUUID(string: "cc0a2290-adde-496d-8d27-f3c107b63fe6") // CHARAC_PEDAL_TORQUE_UUID
    private let socUUID = CBUUID(string: "b907868b-36cf-40a5-855e-e1ea98214156") // CHARAC_SOC_UUID
    private let instantPowerUUID = CBUUID(string: "e5c8a1b4-9c3d-4f0e-9a1b-2d8f0c6a9f47") // CHARAC_INSTANT_POWER_UUID
    private let rangeUUID = CBUUID(string: "d9b1c5e7-8f3e-4a1b-9c2a-5f6e7d8c9a12") // CHARAC_RANGE_UUID
    private let motorTempUUID = CBUUID(string: "a1b2c3d4-e5f6-7890-1234-56789abcdef0") // CHARAC_MOTOR_TEMP_UUID

    // Nom du périphérique cible pour ne se connecter qu'au module du vélo
    private let targetDeviceName = "MESI_eBike_BLE"

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    private var charHandlers: [CBUUID: (Int32) -> Void] = [:]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
        setupHandlers()
    }

    // On scanne pour les périphériques BLE
    func startScanning(deviceName: String? = nil) {
        guard connectionEnabled else { return }
        guard central.state == .poweredOn else { return }
        let options: [String: Any] = [CBCentralManagerScanOptionAllowDuplicatesKey: NSNumber(value: false)]
        central.scanForPeripherals(withServices: [serviceUUID], options: options)
    }

    func stopScanning() {
        central.stopScan()
    }

    func disconnect() {
        if let p = peripheral {
            central.cancelPeripheralConnection(p)
            peripheral = nil
            DispatchQueue.main.async { [weak self] in
                self?.isConnected = false
                self?.isConnecting = false
            }
        }
    }

    // MARK: - Fonctions privées pour la gestion des données et des callbacks

    // Gestion de la mise à jour des données reçues du vélo et de l'appel des callbacks associés
    private func setupHandlers() {
        charHandlers[assistLevelUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.assistLevel = v
                self?.onAssistLevel?(v)
            }
        }
        charHandlers[wheelSpeedUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.wheelSpeed = v
                self?.onWheelSpeed?(v)
            }
        }
        charHandlers[pedalSpeedUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.pedalSpeed = v
                self?.onPedalSpeed?(v)
            }
        }
        charHandlers[pedalTorqueUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.pedalTorque = v
                self?.onPedalTorque?(v)
            }
        }
        charHandlers[socUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.soc = v
                self?.onSoc?(v)
            }
        }
        charHandlers[instantPowerUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.instantPower = v
                self?.onInstantPower?(v)
            }
        }
        charHandlers[rangeUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.range = v
                self?.onRange?(v)
            }
        }
        charHandlers[motorTempUUID] = { [weak self] v in
            DispatchQueue.main.async {
                self?.motorTemp = v
                self?.onMotorTemp?(v)
            }
        }
    }

    // Fonction utilitaire pour dispatcher les callbacks sur le thread principal (vers l'UI)
    private func dispatch(_ cb: ((Int32) -> Void)?, with value: Int32) {
        guard let cb = cb else { return }
        DispatchQueue.main.async {
            cb(value)
        }
    }

    // Fonction utilitaire pour parser les données reçues du vélo en Int32, en tenant compte des différentes tailles possibles (1, 2 ou 4 octets)
    private func parseInt32(from data: Data) -> Int32 {
        switch data.count {
        case 1:
            return Int32(Int8(bitPattern: data[0]))
        case 2:
            let val = data.withUnsafeBytes { $0.load(as: Int16.self) }
            return Int32(Int16(littleEndian: val))
        case 4:
            let val = data.withUnsafeBytes { $0.load(as: Int32.self) }
            return Int32(littleEndian: val)
        default:
            // If length is unusual, try to use first 4 bytes (pad) as little-endian
            var bytes = [UInt8](repeating: 0, count: 4)
            for i in 0..<min(4, data.count) { bytes[i] = data[i] }
            let val = bytes.withUnsafeBytes { $0.load(as: Int32.self) }
            return Int32(littleEndian: val)
        }
    }
}

// MARK: - CBCentralManagerDelegate
extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            // On commznce à scanner si la connexion est activée dès que le Bluetooth est prêt (powered on)
            if connectionEnabled {
                startScanning()
            }
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard connectionEnabled else { return }

        // On filtre les périphériques découverts pour ne se connecter qu'à celui du vélo
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let peripheralName = peripheral.name

        let desiredName = targetDeviceName

        guard advName == desiredName || peripheralName == desiredName else {
            // On ignore si ce n'est pas le bon priphérique
            return
        }

        // Si on est déjà connecté à ce périphérique, on ne fait rien
        if let existing = self.peripheral, existing.identifier == peripheral.identifier {
            return
        }

        // On se connecte au périphérique du vélo
        self.peripheral = peripheral
        self.peripheral?.delegate = self
        // Stop scanning pour économiser de l'énergie une fois qu'on a trouvé le périphérique cible
        central.stopScan()
        DispatchQueue.main.async { [weak self] in
            self?.isConnecting = true
            self?.isConnected = false
        }
        central.connect(peripheral, options: nil)
    }

    // Gestion des événements de connexion, d'échec de connexion et de déconnexion
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        DispatchQueue.main.async { [weak self] in
            self?.isConnected = true
            self?.isConnecting = false
        }
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        self.peripheral = nil
        DispatchQueue.main.async { [weak self] in
            self?.isConnected = false
            self?.isConnecting = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        self.peripheral = nil
        DispatchQueue.main.async { [weak self] in
            self?.isConnected = false
            self?.isConnecting = false
        }
        if connectionEnabled {
            startScanning()
        }
    }
}

// MARK: - CBPeripheralDelegate
// Gestion des événements liés au périphérique connecté, notamment la découverte des services et caractéristiques, et la réception des données via les notifications
extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil else { return }
        guard let services = peripheral.services else { return }
        for service in services where service.uuid == serviceUUID {
            peripheral.discoverCharacteristics(Array(charHandlers.keys), for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil else { return }
        guard let characteristics = service.characteristics else { return }
        for c in characteristics {t
            if (c.properties.contains(.notify) || c.properties.contains(.indicate)) {
                peripheral.setNotifyValue(true, for: c)
            }
            if c.properties.contains(.read) {
                peripheral.readValue(for: c)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        let intValue = parseInt32(from: data)
        if let handler = charHandlers[characteristic.uuid] {
            handler(intValue)
        } else {
            print("Caractéristique inconnue: \(characteristic.uuid)")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil else { return }
        if !characteristic.isNotifying {
            print("Arrêt des notifications pour \(characteristic.uuid)")
        }
    }
}
