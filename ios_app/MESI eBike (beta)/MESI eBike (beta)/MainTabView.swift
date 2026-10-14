//
//  MainTabView.swift
//  MESI eBike
//
//  Created by Ghislain on 27/01/2026.
//

import SwiftUI

// L'enum définit les onglets disponibles
enum AppTab: String, CaseIterable, Identifiable {
    case gaugesV = "Jauges"
    case bikeData = "CAN"
    case route = "Itinéraire"
    case apiResponse = "API"
    
    // Identifiable requiert un id unique
    var id: String { self.rawValue }
    
    // Propriété calculée pour les icônes (SF Symbols)
    var iconName: String {
        switch self {
            case .gaugesV: return "gauge.open.with.lines.needle.33percent"
            case .bikeData: return "bicycle"
            case .route: return "signpost.right"
            case .apiResponse: return "server.rack"
        }
    }
}

struct MainTabView: View {
    // État de sélection : La "Source of Truth" pour l'onglet actif
    @State private var selectedTab: AppTab = .gaugesV
    
    var body: some View {
        // Le constructeur prend un Binding ($) pour permettre une modification bidirectionnelle
        TabView(selection: $selectedTab) {
            // --- Onglet 1 ---
            BikeDataView()
                .tabItem {
                    // Label combine automatiquement Texte et Image pour l'accessibilité
                    Label(AppTab.bikeData.rawValue, systemImage: AppTab.bikeData.iconName)
                }
                .tag(AppTab.bikeData) // Crucial : Associe la vue à la valeur de l'enum
            
            GaugesView()
                .tabItem {
                    // Label combine automatiquement Texte et Image pour l'accessibilité
                    Label(AppTab.gaugesV.rawValue, systemImage: AppTab.gaugesV.iconName)
                }
                .tag(AppTab.gaugesV)
            
            // --- Onglet 2 ---
            RouteView()
                .tabItem {
                    Label(AppTab.route.rawValue, systemImage: AppTab.route.iconName)
                }
                .tag(AppTab.route)
            
            // --- Onglet 3 ---
            APIResponseView()
                .tabItem {
                    Label(AppTab.apiResponse.rawValue, systemImage: AppTab.apiResponse.iconName)
                }
                .tag(AppTab.apiResponse)
        }
        // Personnalisation de la couleur de l'élément actif (Global à la TabView)
        .tint(.blue)
    }
}


#Preview {
    @Previewable @State var btManager = BluetoothManager()
    MainTabView()
        .environment(btManager)
}
