/**
 * @file ble-can-handler.cpp
 * @author Ghislain Roig
 * @brief Ce fichier contient l'implémentation de la fonction \texttt{makeUserDesc}, qui crée un objet \texttt{BLEDescriptor} pour une description utilisateur. Cette fonction est utilisée pour ajouter une description lisible à un service ou une caractéristique BLE, facilitant ainsi la compréhension de leur rôle et de leur contenu lors de l'exploration des services BLE par les clients.
 * 
 * @date 18/05/2026
 */

#include "ble-can-handler.hpp"

BLEDescriptor* makeUserDesc(const char* label) {
    BLEDescriptor* d = new BLEDescriptor(BLEUUID((uint16_t)0x2901));
    d->setValue(label);
    return d;
};