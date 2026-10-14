/**
 * @file bosch-can-decoder.cpp
 * @author Ghislain Roig
 * @brief Ce fichier contient l'implémentation de la fonction \texttt{loopCanAquision}, qui se charge de la lecture des trames CAN depuis le bus, du décodage des données pertinentes, et de l'envoi de ces données vers les queues FreeRTOS correspondantes pour une utilisation ultérieure dans le projet ESP32CANv2. La fonction calcule une moyenne glissante des valeurs reçues, afin de lisser les données avant de les envoyer aux queues.
 * 
 * @date 18/05/2026
 */

#include "bosch-can-decoder.hpp"

static bool isIDAllowed(uint_fast32_t id){
    for (int i = 0; i < numAllowedIDs; i++) {
        if (id == allowedIDs[i]) return true;
    }
    return false;
};

/**
 * @brief Décoder le niveau d'assistance à partir d'une trame CAN. Le niveau d'assistance est codé dans le premier octet de la trame (data[0]) et doit être interprété selon l'énumération Level.
 * @param f 
 * @return LevelIn 
 */
static int_fast16_t decodeAssistLevel(CanFrame f){
    return (int_fast16_t)((f.data[0]));
};

/**
 * @brief Décoder la vitesse de roue à partir d'une trame CAN. La vitesse est codée sur 2 octets (data[0] et data[1]) et doit être multipliée par 0.01 pour obtenir la valeur en km/h.
 * @param f 
 * @return int_fast16_t Vitesse de roue en dm/h
 */
static int_fast16_t decodeWheelSpeed(CanFrame f){
    return (int_fast16_t)(((f.data[0] << 8) | f.data[1]));
};
/**
 * @brief Décoder la vitesse du pédale à partir d'une trame CAN. La vitesse est codée sur 2 octets (data[0] et data[1]) et doit être multipliée par 0.01 pour obtenir la valeur en tr/min.
 * @param f 
 * @return int_fast16_t Vitesse du pédale brute
 */
static int_fast16_t decodePedalSpeed(CanFrame f){
    if (f.data[0] == 0xFF) {
        // Valeur invalide, retourner 0
        return 0;
    }
    return (int_fast16_t)((f.data[0] << 8) | f.data[1]);
};

/**
 * @brief Décoder le couple du pédale à partir d'une trame CAN. Le couple est codé sur 2 octets (data[2] et data[3]) et doit être multiplié par 0.1 pour obtenir la valeur en Nm (en N/dm en brut).
 * @param f 
 * @return int_fast16_t Couple du pédale en N/dm
 */
static int_fast16_t decodePedalTorque(CanFrame f){
    return (int_fast16_t)(((f.data[2] << 8) | f.data[3]));
};

/**
 * @brief Décoder le pourcentage de charge de la batterie à partir d'une trame CAN.
 * @param f 
 * @return int_fast16_t Pourcentage de charge de la batterie
 */
static int_fast16_t decodeSOC(CanFrame f){
    return (int_fast16_t)(f.data[6]);
};

/**
 * @brief Décoder l'autonomie estimée à partir d'une trame CAN. L'autonomie est codée sur 4 octets (data[4] à data[7]) et doit être interprétée comme un entier de 32 bits.
 * @param f 
 * @return int_fast32_t Autonomie estimée en mètres
 */
static int_fast32_t decodeRange(CanFrame f){
    return (int_fast32_t)(((f.data[4] << 24) | f.data[5] << 16) | (f.data[6] << 8) | f.data[7]);
};

/**
 * @brief Décoder la température du moteur à partir d'une trame CAN. La température est codée dans le dernier octet de la trame (data[7]).
 * @param f 
 * @return int_fast16_t Température du moteur en degrés Kelvin
 */
static int_fast16_t decodeMotorTemp(CanFrame f){
    return (int_fast16_t)(((f.data[0] << 8) | f.data[1]));
};

/**
 * @brief Décoder la puissance instantanée à partir d'une trame CAN. La puissance est codée sur 2 octets (data[4] et data[5]) et doit être interprétée comme un entier de 16 bits.
 * @param f 
 * @return int_fast16_t Puissance instantanée en 1/10 de watts
 */
static int_fast16_t decodeInstantPower(CanFrame f){
    return (int_fast16_t)((f.data[4] << 8) | f.data[5]);
};

void loopCanAquision(
    QueueHandle_t* pQAssistLevelData,
    QueueHandle_t* pQWheelSpeedData,
    QueueHandle_t* pQPedalSpeedData,
    QueueHandle_t* pQPedalTorqueData,
    QueueHandle_t* pQSocData,
    QueueHandle_t* pQRangeData,
    QueueHandle_t* pQMotorTempData,
    QueueHandle_t* pQInstantPowerData
){
    CanFrame rxFrame;

    int_fast32_t    assistLevelMeanBuffer[MEAN_SIZE] = {0},
                    wheelSpeedMeanBuffer[MEAN_SIZE] = {0},
                    pedalSpeedMeanBuffer[MEAN_SIZE] = {0},
                    pedalTorqueMeanBuffer[MEAN_SIZE] = {0},
                    socMeanBuffer[MEAN_SIZE] = {0},
                    rangeMeanBuffer[MEAN_SIZE] = {0},
                    motorTempMeanBuffer[MEAN_SIZE] = {0},
                    instantPowerMeanBuffer[MEAN_SIZE] = {0};

    int32_t         assistLevelMean = 0,
                    wheelSpeedMean = 0,
                    pedalSpeedMean = 0,
                    pedalTorqueMean = 0,
                    socMean = 0,
                    rangeMean = 0,
                    motorTempMean = 0,
                    instantPowerMean = 0;

    uint_fast8_t    assistLevelMeanIndex = 0,
                    wheelSpeedMeanIndex = 0,
                    pedalSpeedMeanIndex = 0,
                    pedalTorqueMeanIndex = 0,
                    socMeanIndex = 0,
                    rangeMeanIndex = 0,
                    motorTempMeanIndex = 0,
                    instantPowerMeanIndex = 0;

    #ifdef VERBOSE
        Serial.println("Tâche CAN démarrée sur le core " + String(xPortGetCoreID()));
    #endif

    while(1) {
        // Lecture du bus CAN avec timeout de 10ms
        if (ESP32Can.readFrame(rxFrame, 10)) {
            // Filtrer les IDs non désirés
            if (!isIDAllowed(rxFrame.identifier)) {
                continue;
            }

            switch(rxFrame.identifier){
                case ID_ASSIST_LEVEL:
                    if (assistLevelMeanIndex < MEAN_SIZE) {
                        assistLevelMeanBuffer[assistLevelMeanIndex++] = (int_fast32_t) decodeAssistLevel(rxFrame);
                    } else {
                        assistLevelMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += assistLevelMeanBuffer[i];
                        }
                        assistLevelMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Assist Level Mean: %d\n", assistLevelMean);
                        #endif
                        xQueueSend(*pQAssistLevelData, &assistLevelMean, 0);
                    }
                    break;
                case ID_WHEEL_SPEED:
                    if (wheelSpeedMeanIndex < MEAN_SIZE) {
                        wheelSpeedMeanBuffer[wheelSpeedMeanIndex++] = (int_fast32_t) decodeWheelSpeed(rxFrame);
                    } else {
                        wheelSpeedMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += wheelSpeedMeanBuffer[i];
                        }
                        wheelSpeedMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Wheel Speed Mean: %d\n", wheelSpeedMean);
                        #endif
                        xQueueSend(*pQWheelSpeedData, &wheelSpeedMean, 0);
                    }
                    break;
                case ID_PEDAL_SPEED:
                    if (pedalSpeedMeanIndex < MEAN_SIZE) {
                        pedalSpeedMeanBuffer[pedalSpeedMeanIndex++] = (int_fast32_t) decodePedalSpeed(rxFrame);
                    } else {
                        pedalSpeedMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += pedalSpeedMeanBuffer[i];
                        }
                        pedalSpeedMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Pedal Speed Mean: %d\n", pedalSpeedMean);
                        #endif
                        xQueueSend(*pQPedalSpeedData, &pedalSpeedMean, 0);
                    }
                    break;
                case ID_PEDAL_TORQUE:
                    if (pedalTorqueMeanIndex < MEAN_SIZE) {
                        pedalTorqueMeanBuffer[pedalTorqueMeanIndex++] = (int_fast32_t) decodePedalTorque(rxFrame);
                    } else {
                        pedalTorqueMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += pedalTorqueMeanBuffer[i];
                        }
                        pedalTorqueMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Pedal Torque Mean: %d\n", pedalTorqueMean);
                        #endif
                        xQueueSend(*pQPedalTorqueData, &pedalTorqueMean, 0);
                    }
                    break;
                case ID_SOC:
                    if (socMeanIndex < MEAN_SIZE) {
                        socMeanBuffer[socMeanIndex++] = (int_fast32_t) decodeSOC(rxFrame);
                    } else {
                        socMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += socMeanBuffer[i];
                        }
                        socMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("SOC Mean: %d\n", socMean);
                        #endif
                        xQueueSend(*pQSocData, &socMean, 0);
                    }
                    break;
                case ID_RANGE:
                    if (rangeMeanIndex < MEAN_SIZE) {
                        rangeMeanBuffer[rangeMeanIndex++] = (int_fast32_t) decodeRange(rxFrame);
                    } else {
                        rangeMeanIndex = 0;
                        int_fast64_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += rangeMeanBuffer[i];
                        }
                        rangeMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Range Mean: %d\n", rangeMean);
                        #endif
                        xQueueSend(*pQRangeData, &rangeMean, 0);
                    }
                    break;
                case ID_MOTOR_TEMP:
                    if (motorTempMeanIndex < MEAN_SIZE) {
                        motorTempMeanBuffer[motorTempMeanIndex++] = (int_fast32_t) decodeMotorTemp(rxFrame);
                    } else {
                        motorTempMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += motorTempMeanBuffer[i];
                        }
                        motorTempMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Motor Temp Mean: %d\n", motorTempMean);
                        #endif
                        xQueueSend(*pQMotorTempData, &motorTempMean, 0);
                    }
                    break;
                case ID_INSTANT_POWER:
                    if (instantPowerMeanIndex < MEAN_SIZE) {
                        instantPowerMeanBuffer[instantPowerMeanIndex++] = (int_fast32_t) decodeInstantPower(rxFrame);
                    } else {
                        instantPowerMeanIndex = 0;
                        int_fast32_t sum = 0;
                        for (int i = 0; i < MEAN_SIZE; i++) {
                            sum += instantPowerMeanBuffer[i];
                        }
                        instantPowerMean = sum / MEAN_SIZE;
                        #ifdef VERBOSE
                            Serial.printf("Instant Power Mean: %d\n", instantPowerMean);
                        #endif
                        xQueueSend(*pQInstantPowerData, &instantPowerMean, 0);
                    }
                    break;
                default:
                    #ifdef VERBOSE
                        Serial.printf("ERREUR : Trame CAN reçue - ID: 0x%03X, DLC: %d\n", rxFrame.identifier, rxFrame.data_length_code);
                    #endif
                    break;
            }
        }
        // Petit délai pour éviter de monopoliser le CPU
        vTaskDelay(1 / portTICK_PERIOD_MS);
    }
};