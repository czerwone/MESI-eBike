/**
 * @file main.cpp
 * @author Ghislain Roig
 * @brief Version haut débit d'un système ESP32 capturant des trames CAN désignés, les décodant, et les transmettant via BLE. Les données sont organisées en caractéristiques BLE dédiées, facilitant ainsi leur lecture par les clients BLE.
 * 
 * @date 20/01/2026
 */

#include "bosch-can-decoder.hpp"
#include "ble-can-handler.hpp"
#include "header.hpp"

// Définition des queues FreeRTOS pour chaque type de données à transmettre via BLE
QueueHandle_t qAssistLevelData;
QueueHandle_t qWheelSpeedData;
QueueHandle_t qPedalSpeedData;
QueueHandle_t qPedalTorqueData;
QueueHandle_t qSocData;
QueueHandle_t qRangeData;
QueueHandle_t qMotorTempData;
QueueHandle_t qInstantPowerData;

const char* device_name = DEVICE_NAME;

// Déclaration des caractéristiques BLE
BLEServer* pServer = nullptr;
BLECharacteristic* pAssistLevelCharacteristic = nullptr;
BLECharacteristic* pWheelSpeedCharacteristic = nullptr;
BLECharacteristic* pPedalSpeedCharacteristic = nullptr;
BLECharacteristic* pPedalTorqueCharacteristic = nullptr;
BLECharacteristic* pSocCharacteristic = nullptr;
BLECharacteristic* pInstantPowerCharacteristic = nullptr;
BLECharacteristic* pRangeCharacteristic = nullptr;
BLECharacteristic* pMotorTempCharacteristic = nullptr;
volatile bool deviceConnected = false;
volatile bool oldDeviceConnected = false;

esp_bd_addr_t connectedClientAddr;
bool hasClientAddr = false;

class MyServerCallbacks: public BLEServerCallbacks {
    void onConnect(BLEServer* pServer, esp_ble_gatts_cb_param_t *param) {
        deviceConnected = true;
        
        // Sauvegarder l'adresse MAC du client
        memcpy(connectedClientAddr, param->connect.remote_bda, sizeof(esp_bd_addr_t));
        hasClientAddr = true;
        
        // Optimiser les paramètres de connexion
        pServer->updateConnParams(connectedClientAddr, 6, 12, 0, 500);
        #ifdef VERBOSE
            Serial.println("Client connecté");
        #endif
    };

    void onDisconnect(BLEServer* pServer) {
        deviceConnected = false;
        hasClientAddr = false;
        #ifdef VERBOSE
            Serial.println("Client déconnecté");
        #endif
    };
};

// Tâche 1 : Acquisition des données CAN sur un core
void taskCanAcquisition(void* parameter) {
    loopCanAquision(
        &qAssistLevelData,
        &qWheelSpeedData,
        &qPedalSpeedData,
        &qPedalTorqueData,
        &qSocData,
        &qRangeData,
        &qMotorTempData,
        &qInstantPowerData
    );
}

// Tâche 2 : Envoi des données via BLE sur l'autre core
void taskBleTransmit(void* parameter) {
    int32_t     assistLevelToSend,
                wheelSpeedToSend,
                pedalSpeedToSend,
                pedalTorqueToSend,
                socToSend,
                rangeToSend,
                motorTempToSend,
                instantPowerToSend;

    #ifdef VERBOSE
        uint_fast32_t sentCount = 0;
        uint_fast32_t droppedCount = 0;
        TickType_t lastStatsTime = xTaskGetTickCount();
        Serial.println("Tâche BLE démarrée sur le core " + String(xPortGetCoreID()));
    #endif

    while(1) {
        bool hasSentData = false;

        // Tenter de lire les données de chaque queue et les envoyer via BLE si un client est connecté
        if (deviceConnected) {
            TRY_NOTIFY_QUEUE(qAssistLevelData, assistLevelToSend, pAssistLevelCharacteristic);
            TRY_NOTIFY_QUEUE(qWheelSpeedData, wheelSpeedToSend, pWheelSpeedCharacteristic);
            TRY_NOTIFY_QUEUE(qPedalSpeedData, pedalSpeedToSend, pPedalSpeedCharacteristic);
            TRY_NOTIFY_QUEUE(qPedalTorqueData, pedalTorqueToSend, pPedalTorqueCharacteristic);
            TRY_NOTIFY_QUEUE(qSocData, socToSend, pSocCharacteristic);
            TRY_NOTIFY_QUEUE(qInstantPowerData, instantPowerToSend, pInstantPowerCharacteristic);
            TRY_NOTIFY_QUEUE(qRangeData, rangeToSend, pRangeCharacteristic);
            TRY_NOTIFY_QUEUE(qMotorTempData, motorTempToSend, pMotorTempCharacteristic);
        }
        #ifdef VERBOSE
        else {
            DRAIN_QUEUE(qAssistLevelData, assistLevelToSend);
            DRAIN_QUEUE(qWheelSpeedData, wheelSpeedToSend);
            DRAIN_QUEUE(qPedalSpeedData, pedalSpeedToSend);
            DRAIN_QUEUE(qPedalTorqueData, pedalTorqueToSend);
            DRAIN_QUEUE(qSocData, socToSend);
            DRAIN_QUEUE(qInstantPowerData, instantPowerToSend);
            DRAIN_QUEUE(qRangeData, rangeToSend);
            DRAIN_QUEUE(qMotorTempData, motorTempToSend);
        }
        #endif

        // Calcul de la charge totale des queues pour ajuster dynamiquement le délai de la tâche et éviter les embouteillages
        UBaseType_t queueLoad =
            uxQueueMessagesWaiting(qAssistLevelData) +
            uxQueueMessagesWaiting(qWheelSpeedData) +
            uxQueueMessagesWaiting(qPedalSpeedData) +
            uxQueueMessagesWaiting(qPedalTorqueData) +
            uxQueueMessagesWaiting(qSocData) +
            uxQueueMessagesWaiting(qInstantPowerData) +
            uxQueueMessagesWaiting(qRangeData) +
            uxQueueMessagesWaiting(qMotorTempData);

        if (queueLoad > (QUEUE_SIZE * 5) * 0.8) {
            vTaskDelay(1 / portTICK_PERIOD_MS);
        } else if (queueLoad > (QUEUE_SIZE * 5) * 0.5) {
            vTaskDelay(3 / portTICK_PERIOD_MS);
        } else {
            vTaskDelay(hasSentData ? (1 / portTICK_PERIOD_MS) : (5 / portTICK_PERIOD_MS));
        }
        
        #ifdef VERBOSE
            // Affichage des statistiques toutes les 5 secondes
            if ((xTaskGetTickCount() - lastStatsTime) > pdMS_TO_TICKS(5000)) {
                UBaseType_t queueCountAssist        = uxQueueMessagesWaiting(qAssistLevelData);
                UBaseType_t queueCountWheel         = uxQueueMessagesWaiting(qWheelSpeedData);
                UBaseType_t queueCountPedal         = uxQueueMessagesWaiting(qPedalSpeedData);
                UBaseType_t queueCountTorque        = uxQueueMessagesWaiting(qPedalTorqueData);
                UBaseType_t queueCountSoc           = uxQueueMessagesWaiting(qSocData);
                UBaseType_t queueCountInstantPower  = uxQueueMessagesWaiting(qInstantPowerData);
                UBaseType_t queueCountRange         = uxQueueMessagesWaiting(qRangeData);
                UBaseType_t queueCountMotorTemp     = uxQueueMessagesWaiting(qMotorTempData);
                UBaseType_t queueCountTotal =
                    queueCountAssist + queueCountWheel + queueCountPedal + queueCountTorque + queueCountSoc + queueCountInstantPower + queueCountRange + queueCountMotorTemp;

                Serial.printf("BLE Stats - Envoyees: %lu | Perdues: %lu | Queues A:%u W:%u P:%u T:%u S:%u I:%u R:%u MT:%u | Total: %u/%d (%.1f%%)\n",
                    sentCount, droppedCount,
                    queueCountAssist, queueCountWheel, queueCountPedal, queueCountTorque, queueCountSoc, queueCountInstantPower, queueCountRange, queueCountMotorTemp,
                    queueCountTotal, QUEUE_SIZE * 5,
                    (queueCountTotal * 100.0f) / (QUEUE_SIZE * 5));
                lastStatsTime = xTaskGetTickCount();
            }
        #endif
    }

    #undef TRY_NOTIFY_QUEUE
    #undef DRAIN_QUEUE
}

void setup() {
    #ifdef VERBOSE
        Serial.begin(115200);
        Serial.println("Démarrage du système CAN to BLE...");
    #endif
    
    // Création d'une queue dédiée par variable
    qAssistLevelData        = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qWheelSpeedData         = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qPedalSpeedData         = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qPedalTorqueData        = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qSocData                = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qInstantPowerData       = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qRangeData              = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));
    qMotorTempData          = xQueueCreate(QUEUE_SIZE, sizeof(int32_t));

    // Vérification de la création des queues
    if (qAssistLevelData == NULL || qWheelSpeedData == NULL || qPedalSpeedData == NULL ||
        qPedalTorqueData == NULL || qSocData == NULL || qInstantPowerData == NULL || qRangeData == NULL || qMotorTempData == NULL) {
        #ifdef VERBOSE
            Serial.println("Erreur creation queues");
        #endif
        ESP.restart();
    }
    
    // Initialisation du BLE
    BLEDevice::init(device_name);
    
    // Création du le serveur BLE
    pServer = BLEDevice::createServer();
    pServer->setCallbacks(new MyServerCallbacks());
    
    uint32_t numHandles = 1 + 4 * NUM_CHARACTERISTICS; // 1 pour le service + 7 caractéristiques avec 2 descripteurs chacune
    BLEService *pService = pServer->createService(BLEUUID(SERVICE_UUID), numHandles, 0);
    
    // Création des 7 caractéristiques avec notification
    pAssistLevelCharacteristic = pService->createCharacteristic(
        CHARAC_ASSIST_LEVEL_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pWheelSpeedCharacteristic = pService->createCharacteristic(
        CHARAC_WHEEL_SPEED_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pPedalSpeedCharacteristic = pService->createCharacteristic(
        CHARAC_PEDAL_SPEED_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pPedalTorqueCharacteristic = pService->createCharacteristic(
        CHARAC_PEDAL_TORQUE_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pSocCharacteristic = pService->createCharacteristic(
        CHARAC_SOC_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );
    pInstantPowerCharacteristic = pService->createCharacteristic(
        CHARAC_INSTANT_POWER_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );
    pRangeCharacteristic = pService->createCharacteristic(
        CHARAC_RANGE_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );
    pMotorTempCharacteristic = pService->createCharacteristic(
        CHARAC_MOTOR_TEMP_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_NOTIFY
    );
    
    // Ajout du descripteur pour les notifications
    pAssistLevelCharacteristic->addDescriptor(makeUserDesc("Assist Level [9; 1-4]"));
    pAssistLevelCharacteristic->addDescriptor(new BLE2902());

    pWheelSpeedCharacteristic->addDescriptor(makeUserDesc("Wheel Speed [1/100 km/h]"));
    pWheelSpeedCharacteristic->addDescriptor(new BLE2902());

    pPedalSpeedCharacteristic->addDescriptor(makeUserDesc("Pedal Speed (rpm)"));
    pPedalSpeedCharacteristic->addDescriptor(new BLE2902());

    pPedalTorqueCharacteristic->addDescriptor(makeUserDesc("Pedal Torque [1/10 Nm]"));
    pPedalTorqueCharacteristic->addDescriptor(new BLE2902());

    pSocCharacteristic->addDescriptor(makeUserDesc("Battery SOC [%]"));
    pSocCharacteristic->addDescriptor(new BLE2902());

    pInstantPowerCharacteristic->addDescriptor(makeUserDesc("Instant Power [1/10 W]"));
    pInstantPowerCharacteristic->addDescriptor(new BLE2902());

    pMotorTempCharacteristic->addDescriptor(makeUserDesc("Motor Temperature [1/100 K]"));
    pMotorTempCharacteristic->addDescriptor(new BLE2902());

    pRangeCharacteristic->addDescriptor(makeUserDesc("Estimated Range [m]"));
    pRangeCharacteristic->addDescriptor(new BLE2902());
    
    // Augmentation du MTU pour permettre plus de données par paquet
    BLEDevice::setMTU(MTU);
    
    // Démarrage du service BLE
    pService->start();
    
    // Démarrage de l'advertising BLE
    BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
    pAdvertising->addServiceUUID(SERVICE_UUID);
    pAdvertising->setScanResponse(true);
    pAdvertising->setMinPreferred(0x06);
    pAdvertising->setMinPreferred(0x12);
    BLEDevice::startAdvertising();
    
    #ifdef VERBOSE
        Serial.println("Service BLE démarré - en attente de connexion...");
    #endif
    
    // Initialisation du CAN
    ESP32Can.setPins(CAN_TX, CAN_RX);
    ESP32Can.begin(ESP32Can.convertSpeed(500));
    #ifdef VERBOSE
        Serial.println("Bus CAN initialisé à 500 kbps");
    #endif
    
    // Création des tâches FreeRTOS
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
    
    #ifdef VERBOSE
        Serial.println("Système prêt - tâches FreeRTOS lancées");
    #endif
}

// Fonction loop pour gérer la reconnexion BLE
void loop() {
    if (!deviceConnected && oldDeviceConnected) {
        vTaskDelay(500 / portTICK_PERIOD_MS); // Délai pour la stack BLE
        pServer->startAdvertising();
        #ifdef VERBOSE
            Serial.println("Redémarrage de l'advertising BLE");
        #endif
        oldDeviceConnected = deviceConnected;
    }
    
    // Connexion d'un nouveau device
    if (deviceConnected && !oldDeviceConnected) {
        oldDeviceConnected = deviceConnected;
    }
}