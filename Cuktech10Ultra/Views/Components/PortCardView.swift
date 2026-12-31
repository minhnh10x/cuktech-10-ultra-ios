import SwiftUI

struct PortCardView: View {
    @Environment(\.appLanguage) private var lang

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
        VStack(alignment: .leading, spacing: 10) {
            // Row 1: Port name (guaranteed single-line) + Toggle ONLY — keeps all 4 cards 100% aligned
            HStack(spacing: 6) {
                Circle()
                    .fill(telemetry.isActive ? accentColor : (telemetry.enabled ? Color.white.opacity(0.28) : Color.red.opacity(0.85)))
                    .frame(width: 8, height: 8)
                    .shadow(color: telemetry.isActive ? accentColor.opacity(0.9) : .clear, radius: 5)

                Text(telemetry.port.displayName(in: lang))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { telemetry.enabled },
                    set: { onToggle($0) }
                ))
                .labelsHidden()
                .tint(accentColor)
                .disabled(!isConnected || isBusy)
                .scaleEffect(0.80)
                .frame(width: 42, height: 26)
            }

            // Row 2: Main Wattage ("0" when idle) + Single-line Protocol Pill Badge
            HStack(alignment: .center, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(CuktechCodec.formatMetric(telemetry.powerW, decimals: 1))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(telemetry.isActive ? .white : .white.opacity(0.45))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("W")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white.opacity(0.60))
                }

                Spacer(minLength: 4)

                if !telemetry.enabled {
                    Text(lang.text("TẮT", en: "OFF"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.red.opacity(0.95))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.22), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.red.opacity(0.45), lineWidth: 0.7))
                } else if telemetry.protocolName != "NONE" && telemetry.isActive {
                    Text(protocolBadgeText)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accentColor.opacity(0.28), in: Capsule())
                        .overlay(Capsule().strokeBorder(accentColor.opacity(0.55), lineWidth: 0.8))
                }
            }
            .frame(minHeight: 34)

            // Row 3: Voltage / Current ("0V"/"0A" when idle) + Timer button
            HStack(spacing: 6) {
                Label("\(CuktechCodec.formatMetric(telemetry.voltageV, decimals: 1))V", systemImage: "bolt")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(.white.opacity(0.74))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Label("\(CuktechCodec.formatMetric(telemetry.currentA, decimals: 1))A", systemImage: "waveform.path.ecg")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(.white.opacity(0.74))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 2)
                if telemetry.delayEnabled && telemetry.delayMinutes > 0 {
                    Button(action: onTapTimer) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text(CuktechCodec.formatTimerBadge(telemetry.delayMinutes, in: lang))
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.orange)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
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
                            .foregroundColor(.white.opacity(0.62))
                            .padding(5)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 26)

            // Row 4: Always-present metadata line so cards never stretch unevenly
            Group {
                if telemetry.sharedC3A {
                    Text(lang.text("Cổng C3 & A chia sẻ 5V", en: "Port C3 & A share 5V"))
                        .font(.caption2.weight(.medium))
                        .foregroundColor(.orange)
                } else {
                    Text("\(lang.text("Phiên sạc", en: "Session")): \(CuktechCodec.formatMetric(telemetry.sessionEnergyWh, decimals: 2)) Wh")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white.opacity(telemetry.sessionEnergyWh > 0.005 ? 0.65 : 0.34))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(height: 15, alignment: .leading)

            // Row 5: Luminous power progress bar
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlass(
            cornerRadius: 22,
            tint: accentColor,
            tintOpacity: telemetry.isActive ? 0.14 : 0.06,
            highlighted: telemetry.isActive,
            interactive: true
        )
    }

    private var protocolBadgeText: String {
        if telemetry.protocolPowerW > 0 {
            return "\(telemetry.protocolName) \(telemetry.protocolPowerW)W"
        }
        return telemetry.protocolName
    }
}
