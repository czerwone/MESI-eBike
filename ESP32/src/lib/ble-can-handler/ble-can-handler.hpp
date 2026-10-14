/**
 * @file ble-can-handler.hpp
 * @author Ghislain Roig
 * @brief Ce fichier contient les définitions et les macros nécessaires pour gérer la communication BLE dans le projet ESP32CANv2. Il inclut des fonctions pour créer des descripteurs de caractéristiques BLE, ainsi que des macros pour faciliter la notification des caractéristiques à partir de queues FreeRTOS.
 * 
 * @date 18/05/2026
 */

#ifndef BLE_CAN_HANDLER_H
#define BLE_CAN_HANDLER_H

#include "header.hpp"
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

#ifdef VERBOSE
    #define TRY_NOTIFY_QUEUE(queueHandle, valueVar, characteristicPtr)                       \
        do {                                                                                  \
            if (xQueueReceive((queueHandle), &(valueVar), 0) == pdTRUE && (characteristicPtr) != nullptr) { \
                (characteristicPtr)->setValue((uint8_t*)&(valueVar), sizeof(valueVar));      \
                (characteristicPtr)->notify();                                                \
                hasSentData = true;                                                           \
                sentCount++;                                                                  \
            }                                                                                 \
        } while (0)
#else
    #define TRY_NOTIFY_QUEUE(queueHandle, valueVar, characteristicPtr)                       \
        do {                                                                                  \
            if (xQueueReceive((queueHandle), &(valueVar), 0) == pdTRUE && (characteristicPtr) != nullptr) { \
                (characteristicPtr)->setValue((uint8_t*)&(valueVar), sizeof(valueVar));      \
                (characteristicPtr)->notify();                                                \
                hasSentData = true;                                                           \
            }                                                                                 \
        } while (0)
#endif

#define DRAIN_QUEUE(queueHandle, valueVar)                                                    \
    do {                                                                                      \
        while (xQueueReceive((queueHandle), &(valueVar), 0) == pdTRUE) {                     \
            droppedCount++;                                                                   \
        }                                                                                     \
    } while (0)


BLEDescriptor* makeUserDesc(const char* label);

#endif // BLE_CAN_HANDLER_H