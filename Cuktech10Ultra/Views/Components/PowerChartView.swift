import Charts
import SwiftUI

struct PowerChartView: View {
    @Environment(\.appLanguage) private var lang

    let samples: [PowerSample]
    @State private var showPerPort = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(lang.text("Biểu đồ công suất thực (W)", en: "Real-Time Power (W)"), systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                AdaptiveGlassContainer(spacing: 4) {
                    HStack(spacing: 4) {
                        glassSegmentButton(lang.text("Tổng", en: "Total"), active: !showPerPort) { showPerPort = false }
                        glassSegmentButton(lang.text("4 cổng", en: "4 Ports"), active: showPerPort) { showPerPort = true }
                    }
                    .padding(3)
                    .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.08)
                }
            }

            if samples.count < 2 {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title2)
                        .foregroundColor(.cyan.opacity(0.75))
                    Text(lang.text(
                        "Đang chờ dữ liệu công suất theo thời gian thực từ củ sạc...",
                        en: "Waiting for real-time power readings from charger..."
                    ))
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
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
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.cyan.opacity(0.42), Color.blue.opacity(0.14), Color.cyan.opacity(0.01)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("Total W", item.totalW)
                            )
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2.6))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.cyan, Color.white.opacity(0.9)],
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
                            .foregroundStyle(Color(red: 0.10, green: 0.84, blue: 1.0))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.c2W),
                                series: .value("Port", ChargerPort.c2.displayName(in: lang))
                            )
                            .foregroundStyle(Color(red: 0.22, green: 0.92, blue: 0.68))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.c3W),
                                series: .value("Port", ChargerPort.c3.displayName(in: lang))
                            )
                            .foregroundStyle(Color(red: 0.68, green: 0.56, blue: 1.0))

                            LineMark(
                                x: .value("Time", item.timestamp),
                                y: .value("W", item.aW),
                                series: .value("Port", ChargerPort.a.displayName(in: lang))
                            )
                            .foregroundStyle(Color(red: 1.0, green: 0.68, blue: 0.22))
                        }
                    }
                }
                .chartYScale(domain: 0...max(20.0, peakPower * 1.15))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                            .foregroundStyle(Color.white.opacity(0.14))
                        AxisValueLabel {
                            if let w = value.as(Double.self) {
                                Text("\(Int(w))W")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.62))
                            }
                        }
                    }
                }
                .frame(height: 170)

                if showPerPort {
                    HStack(spacing: 12) {
                        legendDot(ChargerPort.c1.displayName(in: lang), color: Color(red: 0.10, green: 0.84, blue: 1.0))
                        legendDot(ChargerPort.c2.displayName(in: lang), color: Color(red: 0.22, green: 0.92, blue: 0.68))
                        legendDot(ChargerPort.c3.displayName(in: lang), color: Color(red: 0.68, green: 0.56, blue: 1.0))
                        legendDot(ChargerPort.a.displayName(in: lang), color: Color(red: 1.0, green: 0.68, blue: 0.22))
                    }
                    .font(.caption2)
                }
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.08)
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
                .foregroundColor(active ? .white : .white.opacity(0.62))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? Color.cyan.opacity(0.40) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).foregroundColor(.white.opacity(0.74))
        }
    }
}
