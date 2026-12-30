import SwiftUI

struct PortCardView: View {
    let telemetry: PortTelemetry
    let isConnected: Bool
    let isBusy: Bool
    let onToggle: (Bool) -> Void
    let onTapTimer: () -> Void

    private var accentColor: Color {
        switch telemetry.port {
        case .c1: return Color(red: 0.08, green: 0.80, blue: 1.0)
        case .c2: return Color(red: 0.25, green: 0.88, blue: 0.65)
        case .c3: return Color(red: 0.65, green: 0.52, blue: 1.0)
        case .a:  return Color(red: 1.0, green: 0.64, blue: 0.20)
        }
    }

    private var powerRatio: Double {
        guard telemetry.port.maxRatedPowerW > 0 else { return 0 }
        return min(1.0, max(0.0, telemetry.powerW / telemetry.port.maxRatedPowerW))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Top row: Port name + Protocol pill + Toggle
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(telemetry.isActive ? accentColor : (telemetry.enabled ? Color.gray.opacity(0.4) : Color.red.opacity(0.6)))
                        .frame(width: 8, height: 8)
                    Text(telemetry.port.displayName)
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                }

                if telemetry.protocolName != "NONE" && telemetry.isActive {
                    Text(protocolBadgeText)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(accentColor.opacity(0.16), in: Capsule())
                } else if !telemetry.enabled {
                    Text("TẮT")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.red)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.18), in: Capsule())
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { telemetry.enabled },
                    set: { onToggle($0) }
                ))
                .labelsHidden()
                .disabled(!isConnected || isBusy)
                .scaleEffect(0.82)
            }

            // Main Wattage readout
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", telemetry.powerW))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(telemetry.isActive ? .white : .gray)
                Text("W")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if telemetry.sessionEnergyWh > 0.005 {
                    Text(String(format: "%.2f Wh", telemetry.sessionEnergyWh))
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }

            // Voltage / Current / Shared indicator
            HStack(spacing: 10) {
                Label(String(format: "%.1f V", telemetry.voltageV), systemImage: "bolt")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                Label(String(format: "%.1f A", telemetry.currentA), systemImage: "waveform.path.ecg")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                Spacer()
                if telemetry.delayEnabled && telemetry.delayMinutes > 0 {
                    Button(action: onTapTimer) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text("\(telemetry.delayMinutes)p")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if isConnected {
                    Button(action: onTapTimer) {
                        Image(systemName: "timer")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if telemetry.sharedC3A {
                Text("C3 & USB-A đang chia sẻ 5V")
                    .font(.caption2)
                    .foregroundColor(.orange)
            }

            // Progress bar relative to max port rating
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor.opacity(0.75), accentColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(telemetry.isActive ? 6 : 0, geo.size.width * powerRatio))
                        .animation(.easeOut(duration: 0.3), value: powerRatio)
                }
            }
            .frame(height: 5)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(white: 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(telemetry.isActive ? accentColor.opacity(0.38) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var protocolBadgeText: String {
        if telemetry.protocolPowerW > 0 {
            return "\(telemetry.protocolName) \(telemetry.protocolPowerW)W"
        }
        return telemetry.protocolName
    }
}
