import asyncio
import struct
import argparse
from pathlib import Path
from bleak import BleakClient, BleakScanner

# UUIDs correspondant à votre ESP32
SERVICE_UUID = "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
CHARACTERISTIC_UUID = "beb5483e-36e1-4688-b7f5-ea07361b26a8"
DEVICE_NAME = "ESP32_duVelo_BLE"

class CANBLEClient:
    def __init__(self, id_filter=None):
        self.client = None
        self.device_address = None
        self.device = None
        self.frame_count = 0
        self.manual_stop = False
        self.unique_id_file = Path(__file__).resolve().parent / "unique_id.txt"
        self.unique_ids = self._load_existing_ids()
        # Filtre d'IDs à afficher (set d'int). Vide = pas de filtre
        self.id_filter = set(id_filter) if id_filter else self._load_default_id_filter()
        self.stop_event = asyncio.Event() # Utilisé pour arrêter proprement

    def _load_existing_ids(self):
        ids = set()
        if self.unique_id_file.exists():
            for line in self.unique_id_file.read_text(encoding="utf-8").splitlines():
                line = line.strip()
                if not line:
                    continue
                try:
                    ids.add(int(line, 0))
                except ValueError:
                    continue
        return ids

    def _append_unique_id(self, can_id):
        if can_id in self.unique_ids:
            return
        self.unique_ids.add(can_id)
        with self.unique_id_file.open("a", encoding="utf-8") as f:
            f.write(f"0x{can_id:03X}\n")
    
    def _load_default_id_filter(self):
        ids = set()
        default_file = Path(__file__).resolve().parent / "filter_ids.txt"
        if default_file.exists():
            for line in default_file.read_text(encoding="utf-8").splitlines():
                line = line.split('#', 1)[0].strip()
                if not line:
                    continue
                try:
                    ids.add(int(line, 0))
                except ValueError:
                    continue
        return ids
        
    async def scan_for_device(self, timeout=3.0):
        print(f"🔍 Recherche de '{DEVICE_NAME}'...")
        devices = await BleakScanner.discover(timeout=timeout)
        
        for device in devices:
            if device.name == DEVICE_NAME:
                print(f"✅ Trouvé : {device.name} ({device.address})")
                self.device_address = device.address
                self.device = device
                return True
        
        print(f"❌ '{DEVICE_NAME}' non trouvé")
        return False
    
    def parse_can_frame(self, data):
        if len(data) != 14:
            return None
        sof = data[0]
        can_id = struct.unpack('<I', data[1:5])[0]
        data_length = data[5]
        payload = data[6:14]
        
        if sof != 0xAA:
            return None
        
        return {
            'id': can_id,
            'length': data_length,
            'data': payload[:data_length] if data_length <= 8 else payload
        }
    
    def notification_handler(self, sender, data):
        self.frame_count += 1
        frame = self.parse_can_frame(data)
        if frame:
            self._append_unique_id(frame['id'])
            # Appliquer le filtre d'affichage (si défini)
            if self.id_filter and frame['id'] not in self.id_filter:
                return
            data_hex = ' '.join(f"{b:02X}" for b in frame['data'])
            print(f"[{self.frame_count:05d}] CAN ID: 0x{frame['id']:03X} | Len: {frame['length']} | Data: {data_hex}")
        else:
            raw_hex = ' '.join(f"{b:02X}" for b in data)
            print(f"[{self.frame_count:05d}] RAW: {raw_hex}")
    
    

    async def connect_and_listen(self):
        reconnect_delay = 2.0
        while not self.manual_stop:
            if not self.device:
                if not await self.scan_for_device():
                    return
            
            print(f"\n🔗 Connexion à {self.device_address}...")
            self.stop_event.clear()
            def _on_disconnect(_client):
                print("🔌 Déconnexion BLE détectée")
                self.stop_event.set()
            client = BleakClient(self.device, disconnected_callback=_on_disconnect)
            try:
                await client.connect()
                if not client.is_connected:
                    print("❌ Échec de connexion")
                    return
                
                print(f"✅ Connecté à {DEVICE_NAME}")
                
                # --- CORRECTION ICI ---
                # On accède directement aux services (ils sont déjà chargés à la connexion)
                # On vérifie si notre caractéristique est bien présente
                char = client.services.get_characteristic(CHARACTERISTIC_UUID)
                
                if not char:
                    print(f"❌ Caractéristique {CHARACTERISTIC_UUID} non trouvée")
                    # Optionnel : lister ce qui est disponible pour déboguer
                    print("Caractéristiques disponibles :")
                    for s in client.services:
                        for c in s.characteristics:
                            print(f"  - {c.uuid}")
                    return
                # -----------------------

                # Info filtre
                if self.id_filter:
                    print(f"🎯 Filtre actif: {len(self.id_filter)} ID(s)")
                else:
                    print("🎯 Aucun filtre: affichage de tous les IDs")

                print(f"✅ Écoute active sur : {CHARACTERISTIC_UUID}")
                await client.start_notify(CHARACTERISTIC_UUID, self.notification_handler)
                
                await self.stop_event.wait()
                
                await client.disconnect()
                print("✅ Déconnecté proprement")

            except Exception as e:
                print(f"\n❌ Erreur de connexion : {e}")

            if self.manual_stop:
                break

            print(f"⏳ Tentative de reconnexion dans {reconnect_delay:.0f}s...")
            await asyncio.sleep(reconnect_delay)

        print("🚪 Arrêt demandé, on sort de la boucle d'écoute.")

def _parse_ids_arg(ids_str: str):
    ids = set()
    if not ids_str:
        return ids
    for tok in ids_str.replace(';', ',').split(','):
        tok = tok.strip()
        if not tok:
            continue
        try:
            ids.add(int(tok, 0))
        except ValueError:
            continue
    return ids

def _load_ids_file(path_str: str):
    ids = set()
    if not path_str:
        return ids
    p = Path(path_str).expanduser()
    if not p.exists():
        return ids
    for line in p.read_text(encoding="utf-8").splitlines():
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        try:
            ids.add(int(line, 0))
        except ValueError:
            continue
    return ids

async def main():
    print("=" * 60)
    print("   Client BLE Python - Réception de trames CAN")
    print("=" * 60)
    
    parser = argparse.ArgumentParser(description="Client BLE pour trames CAN avec filtre d'IDs")
    parser.add_argument("--ids", help="Liste d'IDs à afficher (ex: 0x123,0x456,291)")
    parser.add_argument("--ids-file", help="Fichier avec un ID par ligne (hex ou déc)")
    args = parser.parse_args()

    # Construire le filtre d'IDs (union des sources)
    id_filter = set()
    id_filter |= _parse_ids_arg(args.ids) if args.ids else set()
    id_filter |= _load_ids_file(args.ids_file) if args.ids_file else set()

    client = CANBLEClient(id_filter=id_filter if id_filter else None)
    
    try:
        await client.connect_and_listen()
    except KeyboardInterrupt:
        print("\n\n⏹️  Arrêt demandé par l'utilisateur (Ctrl+C)")
    finally:
        # On s'assure que la boucle d'attente se termine
        client.stop_event.set()
        print(f"📊 Total de trames reçues : {client.frame_count}")

# --- CETTE PARTIE ÉTAIT MANQUANTE ---
if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass # Géré dans main()