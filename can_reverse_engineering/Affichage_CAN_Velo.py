import asyncio
import struct
from bleak import BleakClient, BleakScanner

# UUIDs correspondant à votre ESP32
SERVICE_UUID = "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
CHARACTERISTIC_UUID = "beb5483e-36e1-4688-b7f5-ea07361b26a8"

# Nom de votre appareil ESP32
DEVICE_NAME = "ESP32_duVelo_BLE"

class CANBLEClient:
    def __init__(self):
        self.client = None
        self.device_address = None
        self.frame_count = 0
        self.frame_queue = asyncio.Queue()  # File d'attente pour les trames
        
    async def scan_for_device(self, timeout=10.0):
        """Recherche l'ESP32 par son nom"""
        print(f"🔍 Recherche de '{DEVICE_NAME}'...")
        devices = await BleakScanner.discover(timeout=timeout)
        
        for device in devices:
            if device.name == DEVICE_NAME:
                print(f"✅ Trouvé : {device.name} ({device.address})")
                self.device_address = device.address
                return True
        
        print(f"❌ '{DEVICE_NAME}' non trouvé")
        print("\n📱 Appareils BLE détectés :")
        for device in devices:
            print(f"   - {device.name or 'Inconnu'} ({device.address})")
        return False
    
    def parse_can_frame(self, data):
        """Décode une trame CAN depuis les données BLE"""
        if len(data) != 14:
            print(f"⚠️ Taille incorrecte : {len(data)} octets (attendu 14)")
            return None
        
        # Décodage du buffer : SOF (1) + ID (4) + LEN (1) + DATA (8)
        sof = data[0]
        can_id = struct.unpack('<I', data[1:5])[0]  # Little-endian 32-bit
        can_len = data[5]
        can_data = data[6:14]
        
        if sof != 0xAA:
            print(f"⚠️ SOF invalide : 0x{sof:02X} (attendu 0xAA)")
            return None
        
        if can_len > 8:
            print(f"⚠️ Longueur invalide : {can_len}")
            return None
        
        return {
            'id': can_id,
            'len': can_len,
            'data': can_data[:can_len]
        }
    
    def notification_handler(self, sender, data):
        """Callback appelé à chaque notification BLE - met en file d'attente"""
        asyncio.create_task(self.frame_queue.put(data))
    
    async def process_frames(self):
        """Traite les trames de la file d'attente en boucle"""
        while True:
            try:
                # Récupère une trame de la file d'attente
                data = await self.frame_queue.get()
                
                # Parse la trame
                frame = self.parse_can_frame(data)
                
                if frame:
                    self.frame_count += 1
                    data_hex = ' '.join(f"{b:02X}" for b in frame['data'])
                    print(f"📦 Trame #{self.frame_count} | ID: 0x{frame['id']:03X} | "
                          f"Len: {frame['len']} | Data: {data_hex}")
                
            except asyncio.CancelledError:
                break
            except Exception as e:
                print(f"❌ Erreur traitement : {e}")
    
    async def connect_and_receive(self):
        """Connexion et réception des trames CAN"""
        if not self.device_address:
            print("❌ Aucune adresse device, lancez scan_for_device() d'abord")
            return
        
        try:
            async with BleakClient(self.device_address) as client:
                self.client = client
                print(f"🔗 Connecté à {self.device_address}")
                
                # Démarre la tâche de traitement des trames
                process_task = asyncio.create_task(self.process_frames())
                
                try:
                    # Active les notifications
                    await client.start_notify(CHARACTERISTIC_UUID, self.notification_handler)
                    print(f"🔔 Notifications activées")
                    print(f"📡 En attente de trames CAN... (Ctrl+C pour arrêter)\n")
                    
                    # Garde la connexion active
                    while client.is_connected:
                        await asyncio.sleep(1)
                        
                except KeyboardInterrupt:
                    print("\n🛑 Arrêt demandé...")
                finally:
                    # Arrête le traitement
                    process_task.cancel()
                    try:
                        await process_task
                    except asyncio.CancelledError:
                        pass
                    
                    # Désactive les notifications
                    await client.stop_notify(CHARACTERISTIC_UUID)
                    print(f"\n📊 Total de trames reçues : {self.frame_count}")
                    
        except Exception as e:
            print(f"❌ Erreur connexion : {e}")

async def main():
    client = CANBLEClient()
    
    # Recherche l'appareil
    if await client.scan_for_device():
        # Se connecte et reçoit les trames
        await client.connect_and_receive()
    else:
        print("\n💡 Vérifiez que l'ESP32 est allumé et à proximité")

if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n👋 Programme terminé")