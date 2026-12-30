import SwiftUI

struct PortCardView: View {
    let telemetry: PortTelemetry
    let isConnected: Bool
    let isBusy: Bool
    let onToggle: (Bool) -> Void
    let onTapTimer: () -> Void

    private var accentColor: Color {
        switch telemetry.port {
        case .c1: return Color(red: 0.10, green: 0.84, blue: 1.0)
        case .c2: return Color(red: 0.22, green: 0.92, blue: 0.68)
        case .c3: return Color(red: 0.68, green: 0.56, blue: 1.0)
        case .a:  return Color(red: 1.0, green: 0.68, blue: 0.22)
        }
    }

    private var powerRatio: Double {
        guard telemetry.port.maxRatedPowerW > 0 else { return 0 }
        return min(1.0, max(0.0, telemetry.powerW / telemetry.port.maxRatedPowerW))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Top row: Glowing dot + Port label + Protocol pill + Toggle
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(telemetry.isActive ? accentColor : (telemetry.enabled ? Color.white.opacity(0.28) : Color.red.opacity(0.8)))
                        .frame(width: 8, height: 8)
                        .shadow(color: telemetry.isActive ? accentColor.opacity(0.9) : .clear, radius: 5)
                    Text(telemetry.port.displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                }

                if telemetry.protocolName != "NONE" && telemetry.isActive {
                    Text(protocolBadgeText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(accentColor.opacity(0.28), in: Capsule())
                        .overlay(Capsule().strokeBorder(accentColor.opacity(0.55), lineWidth: 0.8))
                } else if !telemetry.enabled {
                    Text("TẮT")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.red.opacity(0.95))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.20), in: Capsule())
                }

                Spacer(minLength: 2)

                Toggle("", isOn: Binding(
                    get: { telemetry.enabled },
                    set: { onToggle($0) }
                ))
                .labelsHidden()
                .tint(accentColor)
                .disabled(!isConnected || isBusy)
                .scaleEffect(0.78)
            }

            // Main Wattage readout
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", telemetry.powerW))
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(telemetry.isActive ? .white : .white.opacity(0.45))
                Text("W")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white.opacity(0.60))
                Spacer()
                if telemetry.sessionEnergyWh > 0.005 {
                    Text(String(format: "%.2f Wh", telemetry.sessionEnergyWh))
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white.opacity(0.65))
                }
            }

            // Voltage / Current / Timer action
            HStack(spacing: 8) {
                Label(String(format: "%.1fV", telemetry.voltageV), systemImage: "bolt")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(.white.opacity(0.72))
                Label(String(format: "%.1fA", telemetry.currentA), systemImage: "waveform.path.ecg")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(.white.opacity(0.72))
                Spacer()
                if telemetry.delayEnabled && telemetry.delayMinutes > 0 {
                    Button(action: onTapTimer) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text("\(telemetry.delayMinutes)p")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.22), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.orange.opacity(0.45), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                } else if isConnected {
                    Button(action: onTapTimer) {
                        Image(systemName: "timer")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.white.opacity(0.58))
                            .padding(4)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if telemetry.sharedC3A {
                Text("C3 & USB-A đang chia sẻ 5V")
                    .font(.caption2.weight(.medium))
                    .foregroundColor(.orange)
            }

            // Liquid luminous progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accentColor.opacity(0.65), accentColor, Color.white.opacity(0.85)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(telemetry.isActive ? 8 : 0, geo.size.width * powerRatio))
                        .shadow(color: telemetry.isActive ? accentColor.opacity(0.7) : .clear, radius: 5)
                        .animation(.easeOut(duration: 0.35), value: powerRatio)
                }
            }
            .frame(height: 5.5)
        }
        .padding(14)
        .liquidGlass(
            cornerRadius: 22,
            tint: accentColor,
            tintOpacity: telemetry.isActive ? 0.11 : 0.05,
            highlighted: telemetry.isActive
        )
    }

    private var protocolBadgeText: String {
        if telemetry.protocolPowerW > 0 {
            return "\(telemetry.protocolName) \(telemetry.protocolPowerW)W"
        }
        return telemetry.protocolName
    }
}
