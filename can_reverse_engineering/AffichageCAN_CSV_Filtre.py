import asyncio
import struct
import argparse
import csv
import time
from pathlib import Path
from bleak import BleakClient, BleakScanner

    #décodage
DECODAGE_PROTOCOLE = {
    0x101: [
        ("Tension", 6, 7, 0.001),
        ("Puissance", 4, 5, 0.1),
        ("Courant", 2, 3, 0.001),
    ], 
    0x0D3: [
        ("Couple_chaine", 0, 1, 0.1),
        ("Couple_moteur_nominal", 3, 4, 0.1)
    ],
    0x0D4: [
        ("Puissance_moteur", 0, 1, 0.1)
    ],
    0x048: [
        ("Couple_moteur", 0, 1, 0.1)
    ],
    0x206: [
        ("Couple_pedale", 3, 4, 10)
    ]
}

# UUIDs correspondant à l'esp32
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
        self.csv_file = Path(__file__).resolve().parent / "mesures_can.csv"
        self.id_filter = set(id_filter) if id_filter else self._load_default_id_filter()
        self.stop_event = asyncio.Event()

        # --- INITIALISATION DES COLONNES CSV ---
        self.csv_headers = ["timestamp"]
        self.last_values = {}
        for cid in sorted(list(self.id_filter)):
            if cid in DECODAGE_PROTOCOLE:
                for label, msb, lsb, mult in DECODAGE_PROTOCOLE[cid]:
                    col_name = f"{label}_0x{cid:03X}"
                    self.csv_headers.append(col_name)
                    self.last_values[col_name] = 0
            else:
                col_name = f"ID_0x{cid:03X}_Raw"
                self.csv_headers.append(col_name)
                self.last_values[col_name] = 0

        # Réinitialisation du CSV à chaque lancement
        with open(self.csv_file, 'w', newline='', encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(self.csv_headers)

    def _load_existing_ids(self):
        ids = set()
        if self.unique_id_file.exists():
            for line in self.unique_id_file.read_text(encoding="utf-8").splitlines():
                line = line.strip()
                if not line: continue
                try: ids.add(int(line, 0))
                except ValueError: continue
        return ids

    def _append_unique_id(self, can_id):
        if can_id in self.unique_ids: return
        self.unique_ids.add(can_id)
        with self.unique_id_file.open("a", encoding="utf-8") as f:
            f.write(f"0x{can_id:03X}\n")

    def _load_default_id_filter(self):
        ids = set()
        default_file = Path(__file__).resolve().parent / "filter_ids.txt"
        if default_file.exists():
            for line in default_file.read_text(encoding="utf-8").splitlines():
                line = line.split('#', 1)[0].strip()
                if not line: continue
                try: ids.add(int(line, 0))
                except ValueError: continue
        return ids

    def parse_can_frame(self, data):
        if len(data) != 14 or data[0] != 0xAA: return None
        can_id = struct.unpack('<I', data[1:5])[0]
        return {'id': can_id, 'len': data[5], 'data': data[6:14]}

    def notification_handler(self, sender, data):
        self.frame_count += 1
        frame = self.parse_can_frame(data)
        if frame:
            self._append_unique_id(frame['id'])
            
            # --- CALCUL ET ENREGISTREMENT CSV ---
            if self.id_filter and frame['id'] in self.id_filter:
                cid = frame['id']
                payload = frame['data']
                
                if cid in DECODAGE_PROTOCOLE:
                    for label, msb, lsb, mult in DECODAGE_PROTOCOLE[cid]:
                        # Fusion Hexa -> Decimal : (MSB << 8) | LSB
                        val_brute = (payload[msb] << 8) | payload[lsb]
                        self.last_values[f"{label}_0x{cid:03X}"] = val_brute * mult
                else:
                    self.last_values[f"ID_0x{cid:03X}_Raw"] = payload[0]

                with open(self.csv_file, 'a', newline='', encoding="utf-8") as f:
                    writer = csv.writer(f)
                    row = [time.time()] + [self.last_values[k] for k in self.csv_headers[1:]]
                    writer.writerow(row)

            # --- AFFICHAGE TERMINAL BRUT ---
            if self.id_filter and frame['id'] not in self.id_filter: return
            data_hex = ' '.join(f"{b:02X}" for b in frame['data'][:frame['len']])
            print(f"[{self.frame_count:05d}] CAN ID: 0x{frame['id']:03X} | Len: {frame['len']} | Data: {data_hex}")

    async def connect_and_listen(self):
        reconnect_delay = 2.0
        while not self.manual_stop:
            print(f"🔍 Recherche de '{DEVICE_NAME}'...")
            device = await BleakScanner.find_device_by_name(DEVICE_NAME, timeout=5.0)
            if not device:
                await asyncio.sleep(reconnect_delay)
                continue
            
            self.stop_event.clear()
            def _on_disconnect(_client):
                print("🔌 Déconnexion BLE détectée")
                self.stop_event.set()
            
            async with BleakClient(device, disconnected_callback=_on_disconnect) as client:
                try:
                    print(f"✅ Connecté à {device.address}")
                    await client.start_notify(CHARACTERISTIC_UUID, self.notification_handler)
                    await self.stop_event.wait()
                except Exception as e:
                    print(f"❌ Erreur : {e}")
            
            if self.manual_stop: break
            await asyncio.sleep(reconnect_delay)

def _parse_ids_arg(ids_str: str):
    ids = set()
    if not ids_str: return ids
    for tok in ids_str.replace(';', ',').split(','):
        try: ids.add(int(tok.strip(), 0))
        except: continue
    return ids

async def main():
    parser = argparse.ArgumentParser(description="Client BLE CAN")
    parser.add_argument("--ids", help="IDs à filtrer (ex: 0x101,0x202)")
    args = parser.parse_args()

    id_filter = _parse_ids_arg(args.ids) if args.ids else set()

    client = CANBLEClient(id_filter=id_filter if id_filter else None)
    try:
        await client.connect_and_listen()
    except KeyboardInterrupt:
        print("\n⏹️ Arrêt demandé.")

if __name__ == "__main__":
    asyncio.run(main())