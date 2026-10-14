//
//  btConnectView.swift
//  MESI eBike
//
//  Created by Ghislain on 28/01/2026.
//

import SwiftUI

struct GaugesView: View {
    @Environment(BluetoothManager.self) private var btManager

    let gradient = Gradient(colors: [.blue, .green, .pink])
    
    @State private var lastWheelSpeed: Double? = nil
    @State private var lastTorque: Double? = nil

    private let maxKmh: Double = 45.0
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                MetricGaugeView(
                                value: lastWheelSpeed,
                                unit: "km/h",
                                max: maxKmh,
                                gaugeStyle: .accessoryCircular,
                                gradient: gradient
                            )
                            .padding(.top, 50)
                            .padding(.bottom, 20)
                Text("Vitesse de la roue arrière")
                MetricGaugeView(
                                value: lastTorque,
                                unit: "N.m",
                                max: 100.0,
                                scaleFctr: 1,
                                gaugeStyle: .linearCapacity,
                                gradient: gradient
                            )
                            .padding(.top, 50)
                            .padding(.bottom, 20)
                Text("Moment de force au pédalier")

                Spacer()
            }
            .navigationTitle("Gauges")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 8) {
                        Toggle(isOn: Binding(get: { btManager.isCommunicationEnabled }, set: { btManager.isCommunicationEnabled = $0 })) {
                            HStack(spacing: 6) {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                            }
                        }
                        .toggleStyle(.switch)
                        .help("Enable or disable live data acquisition. Disabled by default to save resources.")
                        .disabled(connectionDisabled)

                        connectionStatusView
                    }
                }
            }
            .padding()
            .onChange(of: btManager.lastReceivedFrame) {_, newFrame in
                if let v = wheelSpeedKmH(from: newFrame) {
                    lastWheelSpeed = v
                }
                if let t = pedalTorque(from: newFrame) {
                    lastTorque = t
                }
            }
            .onChange(of: btManager.isConnected) {_, isConnected in
                if !isConnected {
                    lastWheelSpeed = nil
                    lastTorque = nil
                }
            }
        }
    }
    
    // MARK: - Data extraction and conversion
    
    /// Extracts wheel speed in km/h from a CANFrame if it matches ID 0x0D1.
    /// The payload for this ID is defined as 2 bytes containing a speed in dm/h (unsigned).
    /// Conversion: 1 dm = 0.1 m -> dm/h to km/h: value * 0.01
    private func wheelSpeedKmH(from frame: CANFrame?) -> Double? {
        guard let frame = frame else { return nil }

        let desiredID: UInt32 = 0x0D1
        guard frame.frameID == desiredID else { return nil }
        guard frame.len >= 2 else { return nil }

        let bits = UInt64(bitPattern: frame.payload)
        let rawSwapped = UInt16(truncatingIfNeeded: bits).byteSwapped

        let kmh = Double(rawSwapped) * 0.01
        return kmh
    }
    
    private func pedalTorque(from frame: CANFrame?) -> Double? {
        guard let frame = frame else { return nil }

        let desiredID: UInt32 = 0x206
        guard frame.frameID == desiredID else { return nil }
        guard frame.len >= 8 else { return nil }

        let bits = UInt64(bitPattern: frame.payload)
        let rawSwapped = UInt16(truncatingIfNeeded: (bits >> 16)).byteSwapped
        let torque = Double(rawSwapped) * 0.1

        return torque
    }
    
    // MARK: - Connection status logic
    
    private var connectionDisabled: Bool { btManager.isConnecting && !btManager.isConnected }
    
    private var connectionStatusView: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connectionStatusColor)
                .frame(width: 10, height: 10)
            Text(connectionStatusText)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var connectionStatusText: String {
        if !btManager.isCommunicationEnabled { return "Disabled" }
        if btManager.isConnected { return "Connected" }
        if btManager.isConnecting { return "Connecting..." }
        return "Scanning"
    }

    private var connectionStatusColor: Color {
        if !btManager.isCommunicationEnabled { return Color.gray }
        if btManager.isConnected { return Color.green }
        if btManager.isConnecting { return Color.orange }
        return Color.yellow
    }
}

#Preview {
    @Previewable @State var btManager = BluetoothManager()
    MainTabView()
        .environment(btManager)
}
