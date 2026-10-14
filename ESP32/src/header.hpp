/**
 * @file header.hpp
 * @author Ghislain Roig
 * @brief Ce fichier contient les définitions et les macros nécessaires pour le projet ESP32CANv2.
 * 
 * @date 18/05/2026
 */

#ifndef HEADER_H
#define HEADER_H

#include <ESP32-TWAI-CAN.hpp>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

// #define VERBOSE // Activer les messages de debug dans la console série. À n'activer que pour les tests, car cela peut ralentir considérablement le programme. La version finale NE DOIT PAS comporter de messages de debug.

// Pins de connexion du module CAN
#define CAN_TX 17
#define CAN_RX 16

// MTU maximum pour les caractéristiques BLE
#define MTU 143

#define DEVICE_NAME "MESI_eBike_BLE"

// UUIDs pour le service et les caractéristiques BLE. Elles sont générées aléatoirement pour éviter les conflits avec d'autres services ou caractéristiques BLE existants.
#define NUM_CHARACTERISTICS 8
#define SERVICE_UUID                "70d3c27d-e4ee-43e2-8f27-14f9886e3bcc"
#define CHARACTERISTIC_UUID         "608f6dcc-47d3-404f-b51f-7c33d03d985f"
#define CHARAC_ASSIST_LEVEL_UUID    "a2f4b901-39ef-4072-a51f-249fd58cb358"
#define CHARAC_WHEEL_SPEED_UUID     "d20f8a3d-ee3d-4eac-b3b8-335d81638154"
#define CHARAC_PEDAL_SPEED_UUID     "f45797a6-cd91-4794-8a8b-f8ba535b25db"
#define CHARAC_SOC_UUID             "b907868b-36cf-40a5-855e-e1ea98214156"
#define CHARAC_PEDAL_TORQUE_UUID    "cc0a2290-adde-496d-8d27-f3c107b63fe6"
#define CHARAC_INSTANT_POWER_UUID   "e5c8a1b4-9c3d-4f0e-9a1b-2d8f0c6a9f47"
#define CHARAC_RANGE_UUID           "d9b1c5e7-8f3e-4a1b-9c2a-5f6e7d8c9a12"
#define CHARAC_MOTOR_TEMP_UUID      "a1b2c3d4-e5f6-7890-1234-56789abcdef0"

// IDs des trames CAN à décoder
#define ID_ASSIST_LEVEL 0x03B
#define ID_WHEEL_SPEED 0x0D1
#define ID_PEDAL_SPEED 0x0D2
#define ID_SOC 0x111
#define ID_PEDAL_TORQUE 0x206
#define ID_RANGE 0x202
#define ID_MOTOR_TEMP 0x170
#define ID_INSTANT_POWER 0x101

// Taille des queues FreeRTOS et de la moyenne glissante pour lisser les données acquises dans bosh-can-decoder.cpp
#define QUEUE_SIZE 50
#define MEAN_SIZE 5
#endif // HEADER_H