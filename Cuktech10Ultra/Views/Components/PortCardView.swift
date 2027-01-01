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
            // Row 1: Compact Port Name (C1 / C2 / C3 / USB-A) + Toggle — clean & spacious
            HStack(spacing: 6) {
                Circle()
                    .fill(telemetry.isActive ? accentColor : (telemetry.enabled ? theme.textMuted.opacity(0.6) : theme.redStatus))
                    .frame(width: 8, height: 8)

                Text(telemetry.port.shortName)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)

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
            .frame(height: 26)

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
            .frame(height: 34)

            // Row 3: Dedicated full-width Voltage | Current telemetry strip (never crowded by timer)
            HStack(spacing: 0) {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(telemetry.isActive ? accentColor : theme.textMuted)
                    Text("\(CuktechCodec.formatMetric(telemetry.voltageV, decimals: 1))V")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundColor(telemetry.isActive ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 1, height: 12)

                HStack(spacing: 3) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(telemetry.isActive ? accentColor : theme.textMuted)
                    Text("\(CuktechCodec.formatMetric(telemetry.currentA, decimals: 1))A")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundColor(telemetry.isActive ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 26)
            .background(theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(theme.divider, lineWidth: 0.6)
            )

            // Row 4: Footer — Session Wh (or C3+USB-A 5V notice) on left, Timer pill/button on right
            HStack(spacing: 6) {
                if telemetry.sharedC3A {
                    Text(lang.text("C3 & USB-A: 5V", en: "C3 & USB-A: 5V"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(theme.orangeStatus)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "bolt.batteryblock")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(telemetry.sessionEnergyWh > 0.005 ? theme.textSecondary : theme.textMuted)
                        Text("\(CuktechCodec.formatMetric(telemetry.sessionEnergyWh, decimals: 2)) Wh")
                            .font(.caption2.monospacedDigit().weight(.medium))
                            .foregroundColor(telemetry.sessionEnergyWh > 0.005 ? theme.textSecondary : theme.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }

                Spacer(minLength: 4)

                if telemetry.delayEnabled && telemetry.delayMinutes > 0 {
                    Button(action: onTapTimer) {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                            Text(CuktechCodec.formatTimerBadge(telemetry.delayMinutes, in: lang))
                        }
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundColor(theme.orangeStatus)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(theme.orangeStatus.opacity(theme.isDark ? 0.22 : 0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(theme.orangeStatus.opacity(0.45), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                } else if isConnected {
                    Button(action: onTapTimer) {
                        Image(systemName: "timer")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(theme.surfaceFill, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 24)

            // Row 5: Power progress bar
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
