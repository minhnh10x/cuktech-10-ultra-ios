import SwiftUI

struct PortCardView: View {
    @Environment(\.appLanguage) private var lang
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    let telemetry: PortTelemetry
    let isConnected: Bool
    let isBusy: Bool
    let onToggle: (Bool) -> Void
    let onTapTimer: () -> Void

    private var theme: LiquidTheme {
        LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle)
    }

    private var accentColor: Color {
        theme.portColor(telemetry.port)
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
                    .fill(telemetry.isActive ? accentColor : (telemetry.enabled ? theme.textMuted.opacity(0.6) : theme.redStatus))
                    .frame(width: 8, height: 8)

                Text(telemetry.port.displayName(in: lang))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(theme.textPrimary)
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
                        .foregroundColor(telemetry.isActive ? theme.textPrimary : theme.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("W")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.textSecondary)
                }

                Spacer(minLength: 4)

                if !telemetry.enabled {
                    Text(lang.text("TẮT", en: "OFF"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(theme.redStatus)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(theme.redStatus.opacity(theme.isDark ? 0.22 : 0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(theme.redStatus.opacity(0.45), lineWidth: 0.7))
                } else if telemetry.protocolName != "NONE" && telemetry.isActive {
                    Text(protocolBadgeText)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(theme.isDark ? .white : accentColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accentColor.opacity(theme.isDark ? 0.28 : 0.15), in: Capsule())
                        .overlay(Capsule().strokeBorder(accentColor.opacity(theme.isDark ? 0.55 : 0.42), lineWidth: 0.8))
                }
            }
            .frame(minHeight: 34)

            // Row 3: Voltage / Current ("0V"/"0A" when idle) + Timer button
            HStack(spacing: 6) {
                Label("\(CuktechCodec.formatMetric(telemetry.voltageV, decimals: 1))V", systemImage: "bolt")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Label("\(CuktechCodec.formatMetric(telemetry.currentA, decimals: 1))A", systemImage: "waveform.path.ecg")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundColor(theme.textSecondary)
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
                        .foregroundColor(theme.orangeStatus)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(theme.orangeStatus.opacity(theme.isDark ? 0.22 : 0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(theme.orangeStatus.opacity(0.45), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                } else if isConnected {
                    Button(action: onTapTimer) {
                        Image(systemName: "timer")
                            .font(.caption.weight(.medium))
                            .foregroundColor(theme.textSecondary)
                            .padding(5)
                            .background(theme.surfaceFill, in: Circle())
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
                        .foregroundColor(theme.orangeStatus)
                } else {
                    Text("\(lang.text("Phiên sạc", en: "Session")): \(CuktechCodec.formatMetric(telemetry.sessionEnergyWh, decimals: 2)) Wh")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(telemetry.sessionEnergyWh > 0.005 ? theme.textSecondary : theme.textMuted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(height: 15, alignment: .leading)

            // Row 5: Luminous power progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.surfaceFill)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: theme.isDark
                                    ? [accentColor.opacity(0.65), accentColor, Color.white.opacity(0.85)]
                                    : [accentColor.opacity(0.70), accentColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(telemetry.isActive ? 8 : 0, geo.size.width * powerRatio))
                        .animation(.easeOut(duration: 0.25), value: powerRatio)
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
            interactive: false
        )
    }

    private var protocolBadgeText: String {
        if telemetry.protocolPowerW > 0 {
            return "\(telemetry.protocolName) \(telemetry.protocolPowerW)W"
        }
        return telemetry.protocolName
    }
}
