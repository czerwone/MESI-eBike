import asyncio
import struct
import threading
import queue
import time
from collections import deque
from pathlib import Path

import matplotlib.pyplot as plt
import matplotlib.animation as animation
from bleak import BleakClient, BleakScanner

## Configuration BLE et décodage
SERVICE_UUID = "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
CHARACTERISTIC_UUID = "beb5483e-36e1-4688-b7f5-ea07361b26a8"
DEVICE_NAME = "ESP32_duVelo_BLE"

# Protocol de décodage
DECODAGE_PROTOCOLE = {
    0x101: [("Tension", 6, 7, 0.001), ("Puissance", 4, 5, 0.1), ("Courant", 2, 3, 0.001)], 
    0x0D3: [("Couple_chaine", 0, 1, 0.1), ("Couple_moteur_nom", 3, 4, 0.1)],
    0x0D4: [("Puissance_moteur", 0, 1, 0.1)],
    0x048: [("Couple_moteur", 0, 1, 0.1)],
    0x206: [("Vitesse", 0, 1, 0.01)]
}

# IDs cibles pour le graphique
TARGET_ID_SPEED = 0x206
TARGET_ID_TORQUE = 0x048
TARGET_ID_POWER = 0x0D4

MAX_DATA_POINTS = 100

# Queues pour transférer les données du thread BLE vers le thread Graphique
wheelSpeed_queue = queue.Queue()
torque_queue = queue.Queue()
motorPowerDraw_queue = queue.Queue()

#Logique ble
class CANBLEManager:
    def __init__(self):
        self.stop_event = asyncio.Event()
# Handler pour les notifications BLE (chaque fois que l'esp32 envoie une trame)
    def notification_handler(self, sender, data):
        if len(data) != 14 or data[0] != 0xAA:
            return

        can_id = struct.unpack('<I', data[1:5])[0]
        payload = data[6:14]

        # Dispatch vers les queues de graphique
        if can_id == TARGET_ID_SPEED:
            # Extraction vitesse
            val = (payload[0] << 8 | payload[1]) * 0.01
            wheelSpeed_queue.put(val)
        
        elif can_id == TARGET_ID_TORQUE:
            # Extraction couple
            val = (payload[0] << 8 | payload[1]) * 0.1
            torque_queue.put(val)
            
        elif can_id == TARGET_ID_POWER:
            # Extraction puissance
            val = (payload[0] << 8 | payload[1]) * 0.1
            motorPowerDraw_queue.put(val)
# Fonction pour démarrer la boucle BLE
    async def run_client(self):
        while True:
            print(f"🔍 Recherche de '{DEVICE_NAME}'...")
            device = await BleakScanner.find_device_by_name(DEVICE_NAME, timeout=5.0)
            
            if device:
                print(f"✅ Trouvé : {device.address}. Connexion...")
                try:
                    async with BleakClient(device, timeout=10.0) as client:
                        print("🔗 Connecté !")
                        await client.start_notify(CHARACTERISTIC_UUID, self.notification_handler)
                        # On attend que le programme soit fermé
                        while client.is_connected:
                            await asyncio.sleep(1)
                except Exception as e:
                    print(f"❌ Erreur connexion : {e}")
            
            print("🔄 Tentative de reconnexion dans 2s...")
            await asyncio.sleep(2)
# Fonction pour démarrer la boucle BLE
def start_ble_loop(loop):
    asyncio.set_event_loop(loop)
    ble_manager = CANBLEManager()
    loop.run_until_complete(ble_manager.run_client())


#affichage
data_store = {
    'speed': {'x': deque(maxlen=MAX_DATA_POINTS), 'y': deque(maxlen=MAX_DATA_POINTS), 'count': 0},
    'torque': {'x': deque(maxlen=MAX_DATA_POINTS), 'y': deque(maxlen=MAX_DATA_POINTS), 'count': 0},
    'power': {'x': deque(maxlen=MAX_DATA_POINTS), 'y': deque(maxlen=MAX_DATA_POINTS), 'count': 0}
}

fig, ax = plt.subplots(figsize=(10, 6))
ax.set_title('Télémétrie Vélo - Live BLE')
ax.set_xlabel('Temps (échantillons)')
ax.set_ylabel('Valeurs')
ax.grid(True)

line_speed, = ax.plot([], [], 'b-', label='Vitesse (km/h)')
line_torque, = ax.plot([], [], 'g-', label='Couple (Nm)')
line_power, = ax.plot([], [], 'r-', label='Puissance (W)')
ax.legend(loc='upper left')

#Initiation des lignes du graphique
def init_plot():
    for line in [line_speed, line_torque, line_power]:
        line.set_data([], [])
    return line_speed, line_torque, line_power
# Réinitialise et stocke les données du graphique
def process_queue(q, key):
    updated = False
    while not q.empty():
        try:
            val = q.get_nowait()
            data_store[key]['y'].append(val)
            data_store[key]['x'].append(data_store[key]['count'])
            data_store[key]['count'] += 1
            updated = True
        except queue.Empty:
            break
    return updated
# Met à jour les données du graphique à chaque frame
def update_plot(frame):
    process_queue(wheelSpeed_queue, 'speed')
    process_queue(torque_queue, 'torque')
    process_queue(motorPowerDraw_queue, 'power')

    line_speed.set_data(data_store['speed']['x'], data_store['speed']['y'])
    line_torque.set_data(data_store['torque']['x'], data_store['torque']['y'])
    line_power.set_data(data_store['power']['x'], data_store['power']['y'])

    if data_store['speed']['x'] or data_store['torque']['x'] or data_store['power']['x']:
        ax.relim()
        ax.autoscale_view()
    
    return line_speed, line_torque, line_power

#démarrage
if __name__ == "__main__":
    # boucle pour ble
    new_loop = asyncio.new_event_loop()
    t = threading.Thread(target=start_ble_loop, args=(new_loop,), daemon=True)
    t.start()

    # boucle pour affichage
    print("Démarrage de l'affichage... (Recherche du vélo en cours)")
    ani = animation.FuncAnimation(fig, update_plot, init_func=init_plot, 
                                  blit=False, interval=100, cache_frame_data=False)
    
    plt.show()