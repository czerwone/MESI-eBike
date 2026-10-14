//
//  APIResponseView.swift
//  MESI eBike
//
//  Created by Ghislain on 27/01/2026.
//

import SwiftUI

struct APIResponseView: View {
    @Environment(BluetoothManager.self) private var btManager
    
    // États pour l'interface de debug
    @State private var lastStatus: String = "En attente..."
    @State private var isSending: Bool = false
    @State private var lastSentID: String = "-"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(isSending ? Color.blue : Color.green)
                    .frame(width: 10, height: 10)
                
                Text("Liaison Render :")
                    .font(.caption)
                    .bold()
                
                Text(lastStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            if isSending {
                ProgressView()
                    .controlSize(.mini)
            }
        }
        .padding(8)
        .background(Color(.systemGray6))
        .cornerRadius(8)
        // --- LOGIQUE D'OBSERVATION ---
        .onChange(of: btManager.lastReceivedFrame) { _, newFrame in
            guard let f = newFrame else { return }
            
            // On ne déclenche l'envoi que pour l'ID 0x0D1
            if f.frameID != 0 {
                sendDataToServer(frame: f)
            }
        }
    }
    

    // Fonction d'envoi réseau
    private func sendDataToServer(frame: CANFrame) {
        guard let url = URL(string: "https://serveur-sql-v2.onrender.com/debug-can") else { return }
        
        isSending = true
        
        let payload: [String: Any] = [
            "can_id": String(format: "0x%03X", frame.frameID),
            "valeur": "\(frame.payload)",
            "timestamp": Date().timeIntervalSince1970
        ]
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.isSending = false
                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                    self.lastStatus = "Succès (\(String(format: "%03X", frame.frameID)))"
                } else {
                    self.lastStatus = "Erreur"
                }
            }
        }.resume()
    }
}
#Preview {
     @Previewable @State var btManager = BluetoothManager()
     MainTabView()
         .environment(btManager)
}
