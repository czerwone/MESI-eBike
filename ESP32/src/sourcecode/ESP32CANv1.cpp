/**
 * @file main.cpp
 * @author Ghislain Roig
 * @brief Version 1 du projet ESP32CAN, qui se charge de la lecture des trames CAN depuis le bus et du renvoi brut du flux de données via BLE
 * 
 * @date 20/01/2026
 */


#include <ESP32-TWAI-CAN.hpp>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#define CAN_TX 17
#define CAN_RX 16

// UUIDs pour le service BLE
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8"

// Configuration de la queue FreeRTOS
#define QUEUE_SIZE 50

// OPTION : Filtrage des IDs CAN pour réduire le débit
#define ENABLE_CAN_FILTER
//#define IDENTIFING_BYTES
#ifdef ENABLE_CAN_FILTER
    // Liste des IDs autorisés (accepter uniquement ces IDs)
    uint32_t allowedIDs[] = {0x03B, 0x0D1, 0x0D2, 0x111, 0x206};
    const int numAllowedIDs = sizeof(allowedIDs) / sizeof(allowedIDs[0]);
    
    bool isIDAllowed(uint32_t id) {
        for (int i = 0; i < numAllowedIDs; i++) {
            if (id == allowedIDs[i]) return true;
        }
        return false;
    }
#endif

QueueHandle_t canFrameQueue;

// Structure pour transporter les trames CAN
struct CanMessage {
    uint32_t identifier;
    uint8_t data_length_code;
    uint8_t data[8];
};

// Variables BLE
BLEServer* pServer = nullptr;
BLECharacteristic* pCharacteristic = nullptr;
volatile bool deviceConnected = false;
volatile bool oldDeviceConnected = false;
uint16_t MTU = 143;

// Stocker l'adresse du client connecté pour updateConnParams
esp_bd_addr_t connectedClientAddr;
bool hasClientAddr = false;

const uint8_t SOF_BYTE = 0xAA;
const char* device_name = "ESP32_duVelo_BLE";

// Callback pour les événements de connexion BLE
class MyServerCallbacks: public BLEServerCallbacks {
    void onConnect(BLEServer* pServer, esp_ble_gatts_cb_param_t *param) {
        deviceConnected = true;
        
        // Sauvegarder l'adresse MAC du client
        memcpy(connectedClientAddr, param->connect.remote_bda, sizeof(esp_bd_addr_t));
        hasClientAddr = true;
        
        Serial.println("Client BLE connecté");
        
        // Optimiser les paramètres de connexion
        pServer->updateConnParams(connectedClientAddr, 6, 12, 0, 500);
        Serial.println("Paramètres de connexion optimisés pour débit élevé");
    };

    void onDisconnect(BLEServer* pServer) {
        deviceConnected = false;
        hasClientAddr = false;
        Serial.println("Client BLE déconnecté");
    }
};

// Tâche 1 : Acquisition des données CAN avec filtrage optionnel
void taskCanAcquisition(void* parameter) {
    CanFrame rxFrame;
    CanMessage msg;
    uint32_t totalFrames = 0;
    uint32_t filteredFrames = 0;
    
    Serial.println("Tâche CAN démarrée sur le core " + String(xPortGetCoreID()));
    
    while(1) {
        // Lecture du bus CAN avec timeout de 10ms
        if (ESP32Can.readFrame(rxFrame, 10)) {
            totalFrames++;
            
            #ifdef ENABLE_CAN_FILTER
            // Filtrer les IDs non désirés
            if (!isIDAllowed(rxFrame.identifier)) {
                filteredFrames++;
                continue; // Ignorer cette trame
            }
            #endif
            
            // Préparer le message pour la queue
            msg.identifier = rxFrame.identifier;
            msg.data_length_code = rxFrame.data_length_code;
            
            // Copier les données de manière sécurisée
            memset(msg.data, 0, 8);
            if (rxFrame.data_length_code > 0 && rxFrame.data_length_code <= 8) {
                memcpy(msg.data, rxFrame.data, rxFrame.data_length_code);
            }
            #ifdef IDENTIFING_BYTES
            if(msg.identifier == 0x03B)
                Serial.printf("Assist : %u\n", ((msg.data[0]) & 0xFF));
            #endif
            // Envoyer dans la queue (sans blocage si pleine)
            if (xQueueSend(canFrameQueue, &msg, 0) != pdTRUE) {
                // Queue pleine : trame perdue
                // Note: On ne log pas ici pour ne pas ralentir la tâche CAN
            }
        }
        
        // Petit délai pour éviter de monopoliser le CPU
        vTaskDelay(1 / portTICK_PERIOD_MS);
    }
}

// Tâche 2 : Envoi des données via BLE avec contrôle de débit
void taskBleTransmit(void* parameter) {
    CanMessage msg;
    uint8_t buffer[14]; // 1 SOF + 4 ID + 1 LEN + 8 DATA
    uint32_t sentCount = 0;
    uint32_t droppedCount = 0;
    TickType_t lastStatsTime = xTaskGetTickCount();
    
    Serial.println("Tâche BLE démarrée sur le core " + String(xPortGetCoreID()));
    
    while(1) {
        // Attendre qu'un message soit disponible dans la queue
        // Timeout de 100ms pour permettre l'affichage des stats
        if (xQueueReceive(canFrameQueue, &msg, pdMS_TO_TICKS(100)) == pdTRUE) {
            
            // Envoyer seulement si un client est connecté
            if (deviceConnected && pCharacteristic != nullptr) {
                // Construire le buffer
                buffer[0] = SOF_BYTE;
                memcpy(&buffer[1], &msg.identifier, 4);
                buffer[5] = msg.data_length_code;
                memcpy(&buffer[6], msg.data, 8);
                
                // Envoyer via BLE notify
                pCharacteristic->setValue(buffer, 14);
                pCharacteristic->notify();
                sentCount++;
                
                // CRITIQUE : Délai adaptatif basé sur la charge de la queue
                UBaseType_t queueLoad = uxQueueMessagesWaiting(canFrameQueue);
                
                if (queueLoad > QUEUE_SIZE * 0.8) {
                    // Queue > 80% pleine : mode urgence, délai minimal
                    vTaskDelay(1 / portTICK_PERIOD_MS);
                } else if (queueLoad > QUEUE_SIZE * 0.5) {
                    // Queue > 50% pleine : accélérer légèrement
                    vTaskDelay(3 / portTICK_PERIOD_MS);
                } else {
                    // Queue normale : délai standard pour ne pas saturer BLE
                    vTaskDelay(5 / portTICK_PERIOD_MS);
                }
                
            } else {
                // Client déconnecté : purger la queue pour éviter l'accumulation
                droppedCount++;
                vTaskDelay(1 / portTICK_PERIOD_MS);
            }
        }
        
        // Affichage des statistiques toutes les 5 secondes
        if ((xTaskGetTickCount() - lastStatsTime) > pdMS_TO_TICKS(5000)) {
            UBaseType_t queueCount = uxQueueMessagesWaiting(canFrameQueue);
            Serial.printf("Stats - Envoyées: %lu | Perdues: %lu | Queue: %u/%d (%.1f%%)\n",
                sentCount, droppedCount, queueCount, QUEUE_SIZE, 
                (queueCount * 100.0) / QUEUE_SIZE);

            
            lastStatsTime = xTaskGetTickCount();
        }
    }
}

void setup() {
    Serial.begin(115200);
    Serial.println("Démarrage du système CAN to BLE...");
    
    // Créer la queue pour les trames CAN
    canFrameQueue = xQueueCreate(QUEUE_SIZE, sizeof(CanMessage));
    if (canFrameQueue == NULL) {
        Serial.println("Erreur création queue");
        ESP.restart();
    }
    
    // Initialisation du BLE
    BLEDevice::init(device_name);
    
    // Créer le serveur BLE
    pServer = BLEDevice::createServer();
    pServer->setCallbacks(new MyServerCallbacks());
    
    // Créer le service BLE
    BLEService *pService = pServer->createService(SERVICE_UUID);
    
    // Créer la caractéristique avec notification
    pCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );
    
    // Ajouter le descripteur pour les notifications
    pCharacteristic->addDescriptor(new BLE2902());
    
    // OPTIMISATIONS BLE CRITIQUES pour éviter les embouteillages
    // Augmenter le MTU pour permettre plus de données par paquet
    BLEDevice::setMTU(MTU);
    
    // Démarrer le service
    pService->start();
    
    // Démarrer l'advertising
    BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
    pAdvertising->addServiceUUID(SERVICE_UUID);
    pAdvertising->setScanResponse(true);
    pAdvertising->setMinPreferred(0x06);
    pAdvertising->setMinPreferred(0x12);
    BLEDevice::startAdvertising();
    
    Serial.println("Service BLE démarré - en attente de connexion");
    
    // Initialisation du CAN
    ESP32Can.setPins(CAN_TX, CAN_RX);
    ESP32Can.begin(ESP32Can.convertSpeed(500));
    Serial.println("Bus CAN initialisé");
    
    // Créer les tâches FreeRTOS
    // Tâche CAN sur le core 0 (protocole)
    xTaskCreatePinnedToCore(
        taskCanAcquisition,    // Fonction de la tâche
        "CAN_Acquisition",     // Nom de la tâche
        4096,                  // Taille de la stack
        NULL,                  // Paramètre
        2,                     // Priorité (2 = haute, importante pour CAN)
        NULL,                  // Handle de la tâche
        0                      // Core 0
    );
    
    // Tâche BLE sur le core 1 (communication)
    xTaskCreatePinnedToCore(
        taskBleTransmit,       // Fonction de la tâche
        "BLE_Transmit",        // Nom de la tâche
        4096,                  // Taille de la stack
        NULL,                  // Paramètre
        1,                     // Priorité (1 = normale)
        NULL,                  // Handle de la tâche
        1                      // Core 1
    );
    
    Serial.println("Système prêt");
}

void loop() {
    // Gestion de la reconnexion BLE
    if (!deviceConnected && oldDeviceConnected) {
        vTaskDelay(500 / portTICK_PERIOD_MS); // Délai pour la stack BLE
        pServer->startAdvertising();
        Serial.println("Redémarrage de l'advertising BLE");
        oldDeviceConnected = deviceConnected;
    }
    
    // Connexion d'un nouveau device
    if (deviceConnected && !oldDeviceConnected) {
        oldDeviceConnected = deviceConnected;
    }
    
    // Le loop principal peut rester léger
    vTaskDelay(1000 / portTICK_PERIOD_MS);
}