//
//  MetricGaugeView.swift
//  MESI eBike
//
//  Created by Ghislain on 05/02/2026.
//

import SwiftUI

struct MetricGaugeView<Style: GaugeStyle>: View {
    let value: Double?          // nil = no data
    let unit: String?           // e.g. "km/h"
    let max: Double             // gauge upper bound
    var scaleFctr: CGFloat = 3
    var gaugeStyle: Style
    var gradient: Gradient = Gradient(colors: [.blue, .green, .pink])
    var emptyLabel: String = "--"

    var body: some View {
        VStack(spacing: 8) {
            if let v = value {
                Gauge(value: clamp(v), in: 0...max) {
                    EmptyView()
                } currentValueLabel: {
                    Text(formattedValue(v))
                        .font(.title2)
                }
                .gaugeStyle(gaugeStyle)
                .tint(gradient)
                .scaleEffect(scaleFctr)
            } else {
                Gauge(value: 0, in: 0...max) {
                    EmptyView()
                } currentValueLabel: {
                    Text(emptyLabel)
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .gaugeStyle(gaugeStyle)
                .tint(gradient)
                .scaleEffect(scaleFctr)
            }
        }
    }

    private func clamp(_ v: Double) -> Double {
        min(Swift.max(0, v), max)
    }

    private func formattedValue(_ v: Double) -> String {
        if let unit = unit {
            return String(format: "%.1f %@", v, unit)
        } else {
            return String(format: "%.1f", v)
        }
    }
}

