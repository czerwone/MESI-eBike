/**
 * @file bosch-can-decoder.hpp
 * @author Ghislain Roig
 * @brief Ce fichier contient les définitions et les prototypes de fonctions nécessaires pour décoder les trames CAN reçues du vélo électrique Bosch dans le projet ESP32CANv2.
 * 
 * @date 18/05/2026
 */

#ifndef BOSCH_CAN_DECODER_H
#define BOSCH_CAN_DECODER_H

#include "header.hpp"
#include <ESP32-TWAI-CAN.hpp>

const uint_fast32_t allowedIDs[] = {
    ID_ASSIST_LEVEL,
    ID_WHEEL_SPEED,
    ID_PEDAL_SPEED,
    ID_SOC,
    ID_PEDAL_TORQUE,
    ID_RANGE,
    ID_MOTOR_TEMP,
    ID_INSTANT_POWER
};

const uint_fast8_t numAllowedIDs = sizeof(allowedIDs) / sizeof(allowedIDs[0]);

struct CanMessage {
    uint_fast32_t identifier;
    uint_fast8_t data_length_code;
    uint_fast8_t data[8];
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
);

#endif // BOSCH_CAN_DECODER_H