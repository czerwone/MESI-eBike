import Foundation
import CoreBluetooth
import Observation

// MARK: - Modèle de Données
struct CANFrame: Equatable {
    let sofByte: UInt8
    let frameID: UInt32
    let len: UInt8
    let payload: Int64
}

// MARK: - Bluetooth Manager
@Observable
@MainActor
class BluetoothManager: NSObject {
    // Propriétés observables pour SwiftUI
    var lastReceivedFrame: CANFrame?
    var isConnected = false
    // True when a connection attempt is in progress (not yet connected)
    public private(set) var isConnecting = false
    
    private var centralManager: CBCentralManager!
    private var peripheral: CBPeripheral?

    // Persistence key for the communication toggle
    private let communicationEnabledKey = "com.mesi.ebike.isCommunicationEnabled"

    // Vos UUID spécifiques
    private let serviceUUID = CBUUID(string: "4fafc201-1fb5-459e-8fcc-c5c9c331914b")
    private let characteristicUUID = CBUUID(string: "beb5483e-36e1-4688-b7f5-ea07361b26a8")

    override init() {
        super.init()
        // On initialise le manager sur la queue principale pour simplifier les mises à jour UI
        self.centralManager = CBCentralManager(delegate: self, queue: .main)

        // Load persisted preference and, if enabled, start communication
        // Use UserDefaults directly; default is false when not set
        let saved = UserDefaults.standard.bool(forKey: communicationEnabledKey)
        self.isCommunicationEnabled = saved

        // If saved true and central already powered on, kick off start
        if saved {
            // startCommunication will check centralManager.state
            startCommunication()
        }
    }

    // MARK: - Parsing Logique
    /// Découpe la donnée binaire : ID (4 octets), Len (1 octet), Payload (8 octets)
    private func decodeCANFrame(from data: Data) -> CANFrame? {
        // Une trame CAN complète ici ferait 4 + 1 + 8 = 13 octets
        guard data.count >= 14 else { return nil }
        
        return data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> CANFrame in
            let base = buffer.baseAddress!
            
            let sof = base.loadUnaligned(as: UInt8.self)
            // 1. Frame ID (UInt32) - Offset 0
            let fID = base.loadUnaligned(fromByteOffset: 1, as: UInt32.self)
            
            // 2. Length (UInt8) - Offset 4
            let length = base.loadUnaligned(fromByteOffset: 5, as: UInt8.self)
            
            // 3. Payload (Int64) - Offset 5
            // On utilise littleEndian pour garantir l'intégrité du signe et du poids des octets
            let pLoad = base.loadUnaligned(fromByteOffset: 6, as: Int64.self)
            
            return CANFrame(sofByte: sof, frameID: fID, len: length, payload: pLoad)
        }
    }
    // Persisted toggle: when changed, write to UserDefaults and start/stop comms
    var isCommunicationEnabled: Bool = false {
        didSet {
            // Persist preference immediately
            UserDefaults.standard.set(isCommunicationEnabled, forKey: communicationEnabledKey)
            if isCommunicationEnabled {
                startCommunication()
            } else {
                stopCommunication()
            }
        }
    }

    func startCommunication() {
        if centralManager.state == .poweredOn {
            // 1. Relancer le scan si on n'est pas connecté
            if peripheral == nil {
                // scanning will discover peripherals; connecting will be triggered in didDiscover
                centralManager.scanForPeripherals(withServices: [serviceUUID])
                // mark connecting true when we start scanning with intent to connect
                self.isConnecting = true
            }
            // 2. Ou simplement se reconnecter au périphérique connu
            else if let peripheral = peripheral, peripheral.state == .disconnected {
                // Mark as connecting when we initiate a direct connect
                self.isConnecting = true
                centralManager.connect(peripheral, options: nil)
            }
        }
    }

    func stopCommunication() {
        // 1. Arrêter le scan en cours
        centralManager.stopScan()
        
        // 2. Se déconnecter proprement
        if let peripheral = peripheral {
            // Important : désactiver les notifications avant de couper
            // (Bonne pratique pour libérer les ressources du périphérique)
            disableNotifications()
            centralManager.cancelPeripheralConnection(peripheral)
        }
        
        // Ensure connection flags are cleared
        self.isConnected = false
        self.isConnecting = false
    }
    
    private func disableNotifications() {
        guard let service = peripheral?.services?.first(where: { $0.uuid == serviceUUID }),
              let char = service.characteristics?.first(where: { $0.uuid == characteristicUUID }) else { return }
        
        peripheral?.setNotifyValue(false, for: char)
    }
}

// MARK: - CBCentralManagerDelegate
extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            // Start scanning only when the user-enabled toggle is true
            if isCommunicationEnabled {
                central.scanForPeripherals(withServices: [serviceUUID], options: nil)
            } else {
                // Ensure no scan is running if toggle is off
                central.stopScan()
            }
        } else {
            // Not powered on: ensure scanning/connecting flags are cleared
            central.stopScan()
            self.isConnecting = false
            self.isConnected = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        // Defensive: ignore discoveries if the toggle was turned off
        guard isCommunicationEnabled else { return }
        
        self.peripheral = peripheral
        self.isConnecting = true
        central.connect(peripheral, options: nil)
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        self.isConnected = true
        self.isConnecting = false
        self.peripheral?.delegate = self
        self.peripheral?.discoverServices([serviceUUID])
        central.stopScan()
        let maxLen = peripheral.maximumWriteValueLength(for: .withoutResponse)
        print("Peripheral maximum write value length: \(maxLen)")
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        // Failed to connect — clear connecting flag and ensure not marked connected
        self.isConnecting = false
        self.isConnected = false
    }
    
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        // Clear connection/connecting state on disconnect
        self.isConnected = false
        self.isConnecting = false
    }
}

// MARK: - CBPeripheralDelegate
extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics([characteristicUUID], for: service)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics where characteristic.uuid == characteristicUUID {
            // Activer les notifications pour recevoir les trames en temps réel
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        // Bytes array
        
// Mise à jour de la trame décodée
        if let decodedFrame = decodeCANFrame(from: data) {
            self.lastReceivedFrame = decodedFrame
        }
    }
}
