//
//  MESI_eBike__beta_App.swift
//  MESI eBike (beta)
//
//  Created by Ghislain on 18/05/2026.
//

import SwiftUI

@main
struct MESI_eBike__beta_App: App {
    @State private var btManager = BluetoothManager()
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(btManager)
        }
    }
}
