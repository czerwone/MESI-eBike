//
//  MESI_eBike__Data_Acq__App.swift
//  MESI eBike (Data Acq.)
//
//  Point d'entrée de l'application. Initialise les gestionnaires de localisation, BLE et envoi de données, et configure l'environnement pour les vues SwiftUI. Assure que les données sont prêtes à être collectées et envoyées dès le lancement de l'application.
//
//  Created by Ghislain on 26/03/2026.
//

import SwiftUI

@main
struct MESI_eBike__Data_Acq__App: App {
    // Initialise les instances de gestion de localisation, BLE et envoi de données
    @StateObject private var locationManager = LocationManager.shared
    @StateObject private var bleManager = BLEManager.shared
    @StateObject private var dataSender = DataSender.shared

    init() {

        DataSender.shared.initialize()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(locationManager)
                .environmentObject(bleManager)
        }
    }
}
