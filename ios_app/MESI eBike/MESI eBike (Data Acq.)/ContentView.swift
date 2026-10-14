//
//  ContentView.swift
//  MESI eBike (Data Acq.)
//
//  Interface principale de l'application MESI eBike - Acquisition de données embarquées
//
//  Created by Ghislain on 26/03/2026.
//

import SwiftUI
import CoreLocation

struct ContentView: View {
    // On récupère les managers de localisation et de BLE depuis l'environnement pour les utiliser
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var bleManager: BLEManager
    @ObservedObject private var dataSender = DataSender.shared

    @State private var bleEnabled: Bool = BLEManager.shared.connectionEnabled
    @State private var distanceFilterLocked: Bool = true
    @State private var showAboutSheet: Bool = false

    // Configuration des valeurs max pour les jauges (ajuster selon les données attendues du vélo)
    private let maxTorque: Double = 100.0 // adjust to your bike's expected max torque
    private let maxSpeed: Double = 40.0 // km/h
    private let maxSOC: Double = 100.0 // battery %
    private let maxPower: Double = 100.0 // watts

    // Configuration des textes pour les coordonnées GPS, avec gestion du cas où la localisation n'est pas disponible
    private var longitudeText: String {
        if let loc = locationManager.location {
            return String(format: "%.6f", loc.coordinate.longitude)
        }
        return "—"
    }

    private var latitudeText: String {
        if let loc = locationManager.location {
            return String(format: "%.6f", loc.coordinate.latitude)
        }
        return "—"
    }

    private var altitudeText: String {
        if let loc = locationManager.location {
            return String(format: "%.2f m", loc.altitude)
        }
        return "—"
    }

    private var horizontalAccuracyText: String {
        if let loc = locationManager.location {
            return String(format: "%.2f m", loc.horizontalAccuracy)
        }
        return "—"
    }

    // Le corps de la vue principale, avec une interface utilisateur organisée en cartes pour chaque section fonctionnelle
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color(red: 0.95, green: 0.97, blue: 0.99), Color(red: 0.92, green: 0.95, blue: 0.98)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            // Tout le contenu est dans une ScrollView pour permettre de faire défiler si nécessaire, avec des cartes pour chaque section
            ScrollView {
                VStack(spacing: 24) {
                    // Header avec titre et bouton d'information
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("MESI eBike")
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundColor(.black)
                                Text("Acquisition automatique de données embarquées")
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                            Button(action: {
                                showAboutSheet = true
                            }) {
                                Image(systemName: "info.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(.blue.opacity(0.7))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // Card de connexion BLE - placé en haut pour la visibilité
                    VStack(spacing: 12) {
                        HStack {
                            Toggle(isOn: $bleEnabled) {
                                Text("Connexion au vélo")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .onChange(of: bleEnabled, initial: false) { oldValue, newValue in
                                if !locationManager.isRecording {
                                    BLEManager.shared.connectionEnabled = newValue
                                } else {
                                    bleEnabled = oldValue
                                }
                            }
                            .disabled(locationManager.isRecording)
                            Spacer()
                            HStack(spacing: 8) {
                                statusPillForBLE()
                                Image(systemName: locationManager.isRecording ? "lock.fill" : "lock.open")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(locationManager.isRecording ? .red : .gray)
                            }
                        }
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                    .padding(.horizontal)

                    // Card d'enregistrement de session - avec indicateur d'état et bouton de contrôle
                    VStack(spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(locationManager.isRecording ? Color.red : Color.gray.opacity(0.5))
                                        .frame(width: 10, height: 10)
                                        .animation(locationManager.isRecording ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true) : .default, value: locationManager.isRecording)
                                    
                                    Text("Enregistrement")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.gray)
                                }
                                
                                HStack(spacing: 12) {
                                    Text(locationManager.isRecording ? "En cours..." : "Arrêté")
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundColor(.gray.opacity(0.7))
                                    
                                    Divider()
                                        .opacity(0.3)
                                    
                                    Text("Session #\(locationManager.recordSessionCounter)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.blue)
                                }
                            }
                            
                            Spacer()
                            
                            Button(action: {
                                locationManager.isRecording.toggle()
                                if locationManager.isRecording {
                                    locationManager.startRecording()
                                } else {
                                    locationManager.stopRecording()
                                }
                            }) {
                                Text(locationManager.isRecording ? "Arrêter" : "Démarrer")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(minWidth: 80)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 16)
                                    .background(
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                locationManager.isRecording ? Color.red : Color.green,
                                                locationManager.isRecording ? Color(red: 0.8, green: 0, blue: 0) : Color(red: 0, green: 0.6, blue: 0)
                                            ]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .cornerRadius(8)
                            }
                        }
                    }
                    .padding(14)
                    .background(locationManager.isRecording ? Color(red: 1, green: 0.95, blue: 0.95) : Color(red: 0.98, green: 0.98, blue: 0.98))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(
                                locationManager.isRecording ? Color.red.opacity(0.3) : Color.gray.opacity(0.2),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: locationManager.isRecording ? Color.red.opacity(0.15) : Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
                    .padding(.horizontal)

                    // Gauges section
                    VStack(spacing: 12) {
                        Text("Métriques")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)

                        VStack(spacing: 16) {

                            HStack(spacing: 20) {
                                circularGauge(value: bleManager.isConnected ? Double(bleManager.pedalTorque ?? 0) / 10.0 : 0, max: maxTorque, title: "Couple (Nm)")
                                circularGauge(value: bleManager.isConnected ? Double
                                              (bleManager.wheelSpeed ?? 0) / 100.0 : 0, max: maxSpeed, title: "Vitesse (km/h)")
                            }
                            

                            HStack(spacing: 20) {
                                circularGauge(value: bleManager.isConnected ? Double(bleManager.soc ?? 0) : 0, max: maxSOC, title: "Batterie (%)")
                                circularGauge(value: bleManager.isConnected ? Double(bleManager.instantPower ?? 0) / 10.0 : 0, max: maxPower, title: "Puissance (W)")
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                    .padding(.horizontal)

                    // Card de coordonnées GPS - avec indicateur d'autorisation et bouton pour demander l'autorisation si nécessaire
                    VStack(spacing: 12) {
                        HStack {
                            Text("Coordonnées")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.gray)
                            Spacer()
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(locationPermissionColor())
                                    .frame(width: 8, height: 8)
                                Text(locationPermissionText())
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundColor(.gray.opacity(0.7))
                                
                                if locationManager.authorizationStatus != .authorizedAlways{
                                    Button(action: {
                                        locationManager.requestAuthorization()
                                    }) {
                                        Text("Autoriser")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(.white)
                                            .padding(.vertical, 4)
                                            .padding(.horizontal, 8)
                                            .background(Color.blue)
                                            .cornerRadius(4)
                                    }
                                }
                            }
                        }

                        VStack(spacing: 12) {
                            HStack(spacing: 16) {
                                coordinateRow(label: "Latitude", value: latitudeText, icon: "location.fill")
                                Divider()
                                coordinateRow(label: "Longitude", value: longitudeText, icon: "location.fill")
                            }
                            
                            Divider()
                                .opacity(0.3)
                            
                            HStack(spacing: 16) {
                                coordinateRow(label: "Altitude", value: altitudeText, icon: "arrow.up.right")
                                Divider()
                                coordinateRow(label: "Précision", value: horizontalAccuracyText, icon: "scope")
                            }
                        }
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                    .padding(.horizontal)

                    VStack(spacing: 12) {
                        HStack {
                            Text("Paramètres d'envoi")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.gray)
                            Spacer()
                            Button(action: {
                                if !locationManager.isRecording {
                                    distanceFilterLocked.toggle()
                                }
                            }) {
                                Image(systemName: (locationManager.isRecording || distanceFilterLocked) ? "lock.fill" : "lock.open")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(locationManager.isRecording ? .red : (distanceFilterLocked ? .red : .gray))
                            }
                            .disabled(locationManager.isRecording)
                            .opacity(locationManager.isRecording ? 1.0 : 1.0)
                        }
                        .onChange(of: locationManager.isRecording) { oldValue, newValue in
                            if newValue {
                                distanceFilterLocked = true
                            }
                        }

                        VStack(spacing: 12) {
                            HStack {
                                Text("Seuil de distance pour l'envoi automatique")
                                    .font(.system(size: 14, weight: .regular))
                                Spacer()
                                Text(String(format: "%.1f m", locationManager.distanceFilterMeters))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            
                            Slider(value: $locationManager.distanceFilterMeters, in: 1...50, step: 0.5)
                                .tint(.blue)
                                .disabled(distanceFilterLocked)
                                .opacity(distanceFilterLocked ? 0.5 : 1.0)
                        }

                        Divider()
                            .opacity(0.3)

                        Button(action: {
                            DataSender.shared.sendCurrentData()
                        }) {
                            HStack {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 18))
                                Text("Forcer l'envoi")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        locationManager.location == nil || distanceFilterLocked ? Color.gray.opacity(0.4) : Color.blue,
                                        locationManager.location == nil || distanceFilterLocked ? Color.gray.opacity(0.3) : Color(red: 0, green: 0.4, blue: 1)
                                    ]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .disabled(locationManager.location == nil || distanceFilterLocked)
                        .shadow(color: Color.blue.opacity(0.3), radius: 4, x: 0, y: 2)

                        Divider()
                            .opacity(0.3)

                        Button(action: {
                            locationManager.resetRecordSessionCounter()
                        }) {
                            HStack {
                                Image(systemName: "arrow.clockwise.circle.fill")
                                    .font(.system(size: 18))
                                Text("Réinitialiser le compteur")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        distanceFilterLocked ? Color.gray.opacity(0.4) : Color.orange,
                                        distanceFilterLocked ? Color.gray.opacity(0.3) : Color(red: 1, green: 0.6, blue: 0)
                                    ]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .disabled(distanceFilterLocked)
                        .shadow(color: distanceFilterLocked ? Color.gray.opacity(0.2) : Color.orange.opacity(0.3), radius: 4, x: 0, y: 2)
                        .opacity(distanceFilterLocked ? 0.6 : 1.0)
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                    .padding(.horizontal)

                    Spacer()
                }
                .padding(.vertical, 16)
                .onAppear {
                    self.bleEnabled = BLEManager.shared.connectionEnabled
                }
            }
        }
        .sheet(isPresented: $showAboutSheet) {
            aboutSheet()
        }
    }

    // MARK: - Configuration des sous-vues pour les différentes sections de l'interface

    @ViewBuilder
    private func statusPillForBLE() -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(colorForBLEStatus())
                .frame(width: 12, height: 12)
            Text(textForBLEStatus())
                .font(.subheadline)
        }
    }

    private func textForBLEStatus() -> String {
        if bleManager.isConnected {
            return "Connecté"
        } else if bleManager.isConnecting {
            return "Connexion..."
        } else {
            return "Non connecté"
        }
    }

    private func colorForBLEStatus() -> Color {
        if bleManager.isConnected {
            return .green
        } else if bleManager.isConnecting {
            return .yellow
        } else {
            return .red
        }
    }

    private func locationPermissionText() -> String {
        switch locationManager.authorizationStatus {
        case .authorizedAlways:
            return "Autorisé en permanence"
        case .authorizedWhenInUse:
            return "Autorisé pendant l'utilisation"
        case .denied:
            return "Accès refusé"
        case .restricted:
            return "Accès restreint"
        case .notDetermined:
            return "Autorisation en attente"
        @unknown default:
            return "État inconnu"
        }
    }

    private func locationPermissionColor() -> Color {
        switch locationManager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return .green
        case .denied, .restricted:
            return .red
        case .notDetermined:
            return .orange
        @unknown default:
            return .gray
        }
    }

    @ViewBuilder
    private func circularGauge(value: Double, max: Double, title: String) -> some View {
        let clipped = max > 0 ? min(max, value) : value
        let fraction = max > 0 ? clipped / max : 0

        VStack {
            ZStack {
                Circle()
                    .stroke(lineWidth: 12)
                    .foregroundColor(Color.gray.opacity(0.2))
                    .frame(width: 110, height: 110)

                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .foregroundColor(fraction > 0.66 ? .green : (fraction > 0.33 ? .yellow : .orange))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 110, height: 110)

                VStack {
                    Text(String(format: "%.0f", value))
                        .font(.title2)
                        .bold()
                    Text(title)
                        .font(.caption)
                }
            }
        }
    }

    @ViewBuilder
    private func coordinateRow(label: String, value: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.blue)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.gray)
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.black)
                    .lineLimit(1)
            }
            Spacer()
        }
    }

    @ViewBuilder
    // Vue pour la feuille d'information "À propos"
    private func aboutSheet() -> some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("À propos")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.black)
                Spacer()
                Button(action: {
                    showAboutSheet = false
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.gray.opacity(0.7))
                }
            }
            .padding(16)
            .background(Color.white)
            .border(width: 1, edges: [.bottom], color: Color.gray.opacity(0.2))

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Logo
                    Image("faclogo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 100)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                    
                    // App info
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MESI eBike - Acquisition de Données")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.black)
                        Text("Projet universitaire\nUniversité de Strasbourg\nFaculté de Physique & d'Ingénierie\nMaster 1 Mécatronique et Systèmes Intelligents\nVersion 1.0")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundColor(.gray)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.05))
                    .cornerRadius(8)

                    Divider()

                    // Description
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Description")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                    Text("Cette application est dévelopée dans le cadre du projet universitaire \"VAE : relvé de mesures, exploitation, gestion de parcours par IA\" de M1 MESI à la Faculté de Physique & d'Ingénierie de Strasbourg.\n\n Le smartphone se connecte en Bluetooth (BLE) au module de communication du vélo et réceptionne les données qui lui sont envoyés :\n\n• Vitesse du vélo\n• Vitesse et couple au pédalier\n• État de la batterie (SOC)\n• Puissance moteur instantanée\n• Température du moteur\n• Autonomie estimée par le vélo\n\nSeules certaines données sont affichés dans l'interface de l'application. Toutes les données sont envoyées en temps réel vers une base de données cloud Turso avec les informations GPS que prodiguent le smartphone selon un intervale de distance parcourue par l'utilisateur.")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundColor(.gray)
                            .lineSpacing(2)
                    }

                    Divider()

                    // Features
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Fonctionnalités")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: "record.circle.fill")
                                    .foregroundColor(.red)
                                Text("Enregistrement par session")
                                    .font(.system(size: 12, weight: .regular))
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "location.fill")
                                    .foregroundColor(.green)
                                Text("Suivi GPS")
                                    .font(.system(size: 12, weight: .regular))
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill")
                                    .foregroundColor(.orange)
                                Text("Métriques en temps réel")
                                    .font(.system(size: 12, weight: .regular))
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.down.badge.checkmark.fill")
                                    .foregroundColor(.purple)
                                Text("Acquisition des données")
                                    .font(.system(size: 12, weight: .regular))
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "cloud.fill")
                                    .foregroundColor(.blue)
                                Text("Synchronisation cloud")
                                    .font(.system(size: 12, weight: .regular))
                            }
                        }
                        .foregroundColor(.gray)
                    }

                    Divider()

                    // Technical info
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Informations Techniques")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.black)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Base de données :")
                                    .font(.system(size: 12, weight: .regular))
                                Spacer()
                                Text("Turso Cloud")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            HStack {
                                Text("Protocole :")
                                    .font(.system(size: 12, weight: .regular))
                                Spacer()
                                Text("HTTPS/SQLite")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            HStack {
                                Text("Acquision des données :")
                                    .font(.system(size: 12, weight: .regular))
                                Spacer()
                                Text("ESP32 embarqué sur le vélo")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            HStack {
                                Text("Mode de communication :")
                                    .font(.system(size: 12, weight: .regular))
                                Spacer()
                                Text("Bluetooth BLE")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            HStack {
                                Text("Localisation :")
                                    .font(.system(size: 12, weight: .regular))
                                Spacer()
                                Text("GPS du smartphone")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                        }
                        .foregroundColor(.gray)
                    }

                    Spacer(minLength: 20)
                }
                .padding(16)
            }
        }
        .background(Color.white)
    }
}

extension View {
    func border(width: CGFloat, edges: [Edge], color: Color) -> some View {
        overlay(EdgeBorder(width: width, edges: edges).foregroundColor(color))
    }
}

struct EdgeBorder: Shape {
    var width: CGFloat
    var edges: [Edge]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for edge in edges {
            var x: CGFloat = .zero
            var y: CGFloat = .zero
            var isVertical = false
            switch edge {
            case .top:
                x = rect.minX
                y = rect.minY
                isVertical = false
            case .bottom:
                x = rect.minX
                y = rect.maxY - width
                isVertical = false
            case .leading:
                x = rect.minX
                y = rect.minY
                isVertical = true
            case .trailing:
                x = rect.maxX - width
                y = rect.minY
                isVertical = true
            }

            path.addRect(
                isVertical ? CGRect(x: x, y: y, width: width, height: rect.height)
                    : CGRect(x: x, y: y, width: rect.width, height: width)
            )
        }
        return path
    }
}

#Preview {
    ContentView()
        .environmentObject(LocationManager.shared)
        .environmentObject(BLEManager.shared)
}


