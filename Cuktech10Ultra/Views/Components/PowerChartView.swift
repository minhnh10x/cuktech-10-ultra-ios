import Charts
import SwiftUI

struct PowerChartView: View {
    @Environment(\.appLanguage) private var lang
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    let samples: [PowerSample]
    @State private var showPerPort = false

    private var theme: LiquidTheme {
        LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(lang.text("Biểu đồ công suất thực (W)", en: "Real-Time Power (W)"), systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                AdaptiveGlassContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        glassSegmentButton(lang.text("Tổng", en: "Total"), active: !showPerPort) { showPerPort = false }
                        glassSegmentButton(lang.text("4 cổng", en: "4 Ports"), active: showPerPort) { showPerPort = true }
                    }
                    .padding(3)
                    .liquidGlassCapsule(tint: theme.accent, tintOpacity: 0.08)
                }
            }

            if samples.count < 2 {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title2)
                        .foregroundColor(theme.accent.opacity(0.8))
                    Text(lang.text(
                        "Đang chờ dữ liệu công suất theo thời gian thực từ củ sạc...",
                        en: "Waiting for real-time power readings from charger..."
                    ))
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 155)
            } else {
                Chart {
                    if !showPerPort {
                        ForEach(samples) { item in
                            AreaMark(
                                x: .value("Time", item.timestamp),
                                y: .value("Total W", item.totalW)
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        theme.accent.opacity(theme.isDark ? 0.42 : 0.28),
                                        Color.blue.opacity(theme.isDark ? 0.14 : 0.09),
                                        theme.accent.opacity(0.01),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("Total W", item.totalW)
                            )
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2.6))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: theme.isDark
                                        ? [theme.accent, Color.white.opacity(0.9)]
                                        : [theme.accent, Color.blue],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        }
                    } else {
                        ForEach(samples) { item in
                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.c1W),
                                series: .value("Port", ChargerPort.c1.displayName(in: lang))
                            )
                            .foregroundStyle(theme.portColor(.c1))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.c2W),
                                series: .value("Port", ChargerPort.c2.displayName(in: lang))
                            )
                            .foregroundStyle(theme.portColor(.c2))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.c3W),
                                series: .value("Port", ChargerPort.c3.displayName(in: lang))
                            )
                            .foregroundStyle(theme.portColor(.c3))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.aW),
                                series: .value("Port", ChargerPort.a.displayName(in: lang))
                            )
                            .foregroundStyle(theme.portColor(.a))
                        }
                    }
                }
                .chartYScale(domain: 0...max(20.0, peakPower * 1.15))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                            .foregroundStyle(theme.divider)
                        AxisValueLabel {
                            if let w = value.as(Double.self) {
                                Text("\(Int(w))W")
                                    .font(.caption2)
                                    .foregroundColor(theme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 170)

                if showPerPort {
                    HStack(spacing: 10) {
                        legendDot(ChargerPort.c1.displayName(in: lang), color: theme.portColor(.c1))
                        legendDot(ChargerPort.c2.displayName(in: lang), color: theme.portColor(.c2))
                        legendDot(ChargerPort.c3.displayName(in: lang), color: theme.portColor(.c3))
                        legendDot(ChargerPort.a.displayName(in: lang), color: theme.portColor(.a))
                    }
                    .font(.caption2)
                }
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.08)
    }

    private var peakPower: Double {
        samples.map(\.totalW).max() ?? 0
    }

    private func glassSegmentButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundColor(active ? (theme.isDark ? .white : .white) : theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    active ? theme.accent.opacity(theme.isDark ? 0.45 : 0.85) : Color.clear,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .foregroundColor(theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.80)
        }
    }
}
