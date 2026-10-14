//
//  BikeDataView.swift
//  MESI eBike
//
//  Created by Ghislain on 27/01/2026.
//

import SwiftUI

struct BikeDataView: View {
    // Bucketed buffer of received frames keyed by filter value ("all", "id:0x1A2B", "len:8")
    @State private var framesByKey: [String: [CANFrame]] = [:]
    // Master buffer that always contains all received frames (unfiltered)
    @State private var allFrames: [CANFrame] = []
    @Environment(BluetoothManager.self) private var btManager
    // Toggle to enable/disable data acquisition. When disabled incoming frames
    // are ignored (not read, not stored, not displayed).
    // Default to false on startup.
    @State private var isAcquiring: Bool = false
    
    // Sheet and filter state
    @State private var showFilterSheet: Bool = false
    @State private var filterByID: Bool = false
    @State private var filterIDText: String = "" // hex, e.g. "0x1A2B"
    @State private var filterByLength: Bool = false
    @State private var filterLengthValue: Int = 8
    
    // default key for the unfiltered 'all' bucket
    private let allKey = "all"
    
    // MARK: - On-disk logging helpers
    private var logFileURL: URL {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("frames.log")
    }
    
    private func appendFrameToDisk(_ frame: CANFrame) {
        // Build a single-line log entry: ISO8601 timestamp, ID hex, len, payload hex
        let idHex = String(format: "0x%03X", frame.frameID)
        let len = frame.len
        // Use spaced hex (same format as the UI) for disk logging
        let payloadHex = payloadHexString(for: frame, spaced: true)
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(timestamp) ID:\(idHex) len:\(len) payload:[\(payloadHex)]\n"
        guard let data = line.data(using: .utf8) else { return }
        
        DispatchQueue.global(qos: .background).async {
            let url = logFileURL
            let fm = FileManager.default
            if fm.fileExists(atPath: url.path) {
                if let fh = FileHandle(forWritingAtPath: url.path) {
                    fh.seekToEndOfFile()
                    fh.write(data)
                    fh.closeFile()
                } else {
                    // Fallback: try writing the data by appending to the file
                    if let fh2 = try? FileHandle(forUpdating: url) {
                        fh2.seekToEndOfFile()
                        fh2.write(data)
                        try? fh2.close()
                    }
                }
            } else {
                fm.createFile(atPath: url.path, contents: data, attributes: nil)
            }
        }
    }
    
    // Format the 8-byte payload as hex bytes, spaced if requested.
    private func payloadHexString(for frame: CANFrame, spaced: Bool = true) -> String {
        let bits = UInt64(bitPattern: frame.payload)
        var bytes: [UInt8] = []
        for i in 0..<8 {
            let b = UInt8((bits >> (8 * i)) & 0xFF)
            bytes.append(b)
        }
        let used = max(0, min(Int(frame.len), bytes.count))
        guard used > 0 else { return "" }
        let slice = bytes[0..<used]
        if spaced {
            return slice.map { String(format: "%02X", $0) }.joined(separator: " ")
        } else {
            return slice.map { String(format: "%02X", $0) }.joined()
        }
    }
    
    private func clearLogFile() {
        let url = logFileURL
        try? FileManager.default.removeItem(at: url)
    }
    
    // Helper helpers to build bucket keys
    private func bucketKeyForID(_ id: UInt32) -> String { return String(format: "id:0x%03X", id) }
    private func bucketKeyForLength(_ len: UInt8) -> String { return "len:\(len)" }
    
    // Parse the current filterIDText into a UInt32 if possible
    private func parsedFilterID() -> UInt32? {
        let trimmed = filterIDText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hex = trimmed.lowercased().hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
        return UInt32(hex, radix: 16)
    }
    
    // Compute the active bucket key based on the single-active-filter rule
    private var activeBucketKey: String {
        if filterByID {
            if let id = parsedFilterID() {
                return bucketKeyForID(id)
            } else {
                return "__invalid_id__"
            }
        } else if filterByLength {
            return bucketKeyForLength(UInt8(filterLengthValue))
        } else {
            return allKey
        }
    }
    
    // Exposed visible frames (the currently selected bucket).
    // We show previously-received frames even when acquisition is disabled.
    private var visibleFrames: [CANFrame] {
        return framesByKey[activeBucketKey] ?? []
    }
    
    // Computed visible indices into `visibleFrames` for scrollTo
    private var visibleIndices: [Int] {
        return Array(visibleFrames.indices)
    }
    
    // Rebuild or create the bucket for the currently active filter from master `allFrames`.
    // This is called when a filter key is first selected or when filter parameters change.
    private func populateActiveBucketIfNeeded() {
        let key = activeBucketKey
        // If key is invalid placeholder, ensure bucket exists empty
        if key == "__invalid_id__" {
            framesByKey[key] = []
            return
        }
        if framesByKey[key] == nil {
            // Build the bucket from history in allFrames
            if key == allKey {
                framesByKey[allKey] = allFrames
            } else if key.hasPrefix("id:") {
                // parse id from key
                if let hex = key.split(separator: ":").last {
                    if let id = UInt32(String(hex).replacingOccurrences(of: "0x", with: ""), radix: 16) {
                        framesByKey[key] = allFrames.filter { $0.frameID == id }
                    } else {
                        framesByKey[key] = []
                    }
                } else {
                    framesByKey[key] = []
                }
            } else if key.hasPrefix("len:") {
                if let lenStr = key.split(separator: ":").last, let lenVal = UInt8(lenStr) {
                    framesByKey[key] = allFrames.filter { $0.len == lenVal }
                } else {
                    framesByKey[key] = []
                }
            } else {
                framesByKey[key] = []
            }
        }
    }
    
    // Rebuild visible bucket when filters change
    private func applyFilters() {
        // Enforce single active filter: onChange handlers will ensure only one filter is enabled
        // Make sure the active bucket exists and is populated from history
        populateActiveBucketIfNeeded()
    }
    
    // Small helpers to simplify the view and reduce compiler type-checking complexity
    // (connection button removed) -- connection state still available via btManager
     
    // Small status indicator for the communication state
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
    
    @ViewBuilder
    private func frameRow(_ frame: CANFrame) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Frame ID", value: String(format: "0x%03X", frame.frameID))
            LabeledContent("Data Length", value: "\(frame.len) octets")
            LabeledContent("Payload Raw", value: payloadHexString(for: frame, spaced: true))
        }
        .padding(8)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(8)
    }
    
    private var controlsView: some View {
        HStack(spacing: 12) {
            Button(action: {
                withAnimation {
                    allFrames.removeAll()
                    framesByKey.removeAll()
                    clearLogFile()
                }
            }) {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            
            // Toggle to enable/disable data acquiring (disabled by default)
            Toggle(isOn: Binding(get: { btManager.isCommunicationEnabled }, set: { btManager.isCommunicationEnabled = $0 })) {
                HStack(spacing: 6) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                }
            }
            .toggleStyle(.switch)
            .help("Enable or disable live data acquisition. Disabled by default to save resources.")
            
            // Small status indicator near the toggle
            connectionStatusView
            
            HStack {
                Spacer()
                
                // This toggle controls whether received frames are processed and stored.
                Toggle(isOn: $isAcquiring) {
                    HStack(spacing: 6) {
                        Image(systemName: isAcquiring ? "play.fill" : "pause.fill")
                    }
                }
                .toggleStyle(.switch)
                .help("Enable or disable data acquisition. When disabled, incoming frames are ignored and not stored.")
            }
            Button(action: { showFilterSheet = true }) {
                Image(systemName: "line.horizontal.3.decrease.circle")
            }
            .buttonStyle(.bordered)
            .help("Open filters")
        }
        .padding(.horizontal, 6)
    }
    
    private var framesListView: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if visibleIndices.isEmpty {
                            Text("En attente de données... ou aucun résultat pour le filtre")
                                .italic()
                                .padding(.vertical, 8)
                        } else {
                            ForEach(visibleIndices, id: \.self) { i in
                                frameRow(visibleFrames[i]).id(i)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
                .onAppear {
                    populateActiveBucketIfNeeded()
                    // If acquisition is enabled, autoscroll to the bottom on appear.
                    if isAcquiring, let lastVisible = visibleIndices.last { proxy.scrollTo(lastVisible, anchor: .bottom) }
                }
                .onChange(of: visibleFrames) { _, _ in
                    // Only auto-scroll while actively acquiring (when frames are being appended).
                    guard isAcquiring else { return }
                    if let lastVisible = visibleIndices.last { withAnimation { proxy.scrollTo(lastVisible, anchor: .bottom) } }
                }
                .onChange(of: btManager.lastReceivedFrame) { _, newFrame in
                    // Ignore frames unless both Bluetooth communication and acquisition are enabled.
                    guard btManager.isCommunicationEnabled && isAcquiring else { return }
                    guard let f = newFrame else { return }
                    if allFrames.last != f {
                        allFrames.append(f)
                        var allBucket = framesByKey[allKey] ?? []
                        allBucket.append(f)
                        framesByKey[allKey] = allBucket
                        if filterByID, let id = parsedFilterID(), f.frameID == id {
                            let k = bucketKeyForID(id)
                            var b = framesByKey[k] ?? []
                            b.append(f)
                            framesByKey[k] = b
                        } else if filterByLength, Int(f.len) == filterLengthValue {
                            let k = bucketKeyForLength(f.len)
                            var b = framesByKey[k] ?? []
                            b.append(f)
                            framesByKey[k] = b
                        }
                        appendFrameToDisk(f)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    var body: some View {
        NavigationStack {
            GroupBox(label: Label("Flux de données brutes", systemImage: "01.circle")) {
                controlsView
                framesListView
            }
            .padding()
            // Persist acquisition toggle changes so the default stays consistent
            .onChange(of: isAcquiring) { _, newVal in
                UserDefaults.standard.set(newVal, forKey: "MESI_isAcquiring")
            }
            .onChange(of: filterByID) { _, newVal in
                if newVal { filterByLength = false }
                applyFilters()
            }
            .onChange(of: filterIDText) { _, _ in
                if filterByID {
                    populateActiveBucketIfNeeded()
                }
                applyFilters()
            }
            .onChange(of: filterByLength) { _, newVal in
                if newVal { filterByID = false }
                applyFilters()
            }
            .onChange(of: filterLengthValue) { _, _ in
                if filterByLength {
                    populateActiveBucketIfNeeded()
                }
                applyFilters()
            }
            .sheet(isPresented: $showFilterSheet) {
                // Filter sheet content
                NavigationStack {
                    Form {
                        Section(header: Text("Filtrer par ID")) {
                            Toggle(isOn: $filterByID) {
                                Text("Activer")
                            }
                            TextField("0x0D1", text: $filterIDText)
                                .disabled(!filterByID)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                        }
                        
                        Section(header: Text("Filtrer par longueur")) {
                            Toggle(isOn: $filterByLength) {
                                Text("Activer filtre par longueur")
                            }
                            HStack {
                                Text("Length : \(filterLengthValue)")
                                Spacer()
                                Stepper(value: $filterLengthValue, in: 0...8) {
                                    Text("\(filterLengthValue)")
                                }
                                .labelsHidden()
                            }
                            .disabled(!filterByLength)
                        }
                        
                        Section {
                            Button("Reset filters") {
                                filterByID = false
                                filterIDText = ""
                                filterByLength = false
                                filterLengthValue = 8
                                // applyFilters will be called by onChange handlers
                                applyFilters()
                            }
                            .foregroundColor(.red)
                        }
                    }
                    .navigationTitle("Filtres")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Terminé") {
                                showFilterSheet = false
                            }
                        }
                    }
                }
            }
        }
    }
}

#Preview {
     @Previewable @State var btManager = BluetoothManager()
     MainTabView()
         .environment(btManager)
}
