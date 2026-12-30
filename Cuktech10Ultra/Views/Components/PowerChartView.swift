import Charts
import SwiftUI

struct PowerChartView: View {
    let samples: [PowerSample]
    @State private var showPerPort = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Biểu đồ công suất thực (W)", systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                Spacer()
                Picker("Chế độ", selection: $showPerPort) {
                    Text("Tổng").tag(false)
                    Text("4 cổng").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 132)
            }

            if samples.count < 2 {
                VStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title3)
                        .foregroundColor(.secondary)
                    Text("Đang thu thập dữ liệu công suất theo thời gian thực...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 150)
            } else {
                Chart {
                    if !showPerPort {
                        ForEach(samples) { item in
                            AreaMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("Tổng W", item.totalW)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.cyan.opacity(0.35), Color.cyan.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            LineMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("Tổng W", item.totalW)
                            )
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                            .foregroundStyle(Color.cyan)
                        }
                    } else {
                        ForEach(samples) { item in
                            LineMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("W", item.c1W),
                                series: .value("Cổng", "C1")
                            )
                            .foregroundStyle(Color(red: 0.08, green: 0.80, blue: 1.0))

                            LineMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("W", item.c2W),
                                series: .value("Cổng", "C2")
                            )
                            .foregroundStyle(Color(red: 0.25, green: 0.88, blue: 0.65))

                            LineMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("W", item.c3W),
                                series: .value("Cổng", "C3")
                            )
                            .foregroundStyle(Color(red: 0.65, green: 0.52, blue: 1.0))

                            LineMark(
                                x: .value("Thời gian", item.timestamp),
                                y: .value("W", item.aW),
                                series: .value("Cổng", "USB-A")
                            )
                            .foregroundStyle(Color(red: 1.0, green: 0.64, blue: 0.20))
                        }
                    }
                }
                .chartYScale(domain: 0...max(20.0, peakPower * 1.15))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                            .foregroundStyle(Color.white.opacity(0.12))
                        AxisValueLabel {
                            if let w = value.as(Double.self) {
                                Text("\(Int(w))W")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .frame(height: 165)

                if showPerPort {
                    HStack(spacing: 14) {
                        legendDot("C1", color: Color(red: 0.08, green: 0.80, blue: 1.0))
                        legendDot("C2", color: Color(red: 0.25, green: 0.88, blue: 0.65))
                        legendDot("C3", color: Color(red: 0.65, green: 0.52, blue: 1.0))
                        legendDot("USB-A", color: Color(red: 1.0, green: 0.64, blue: 0.20))
                    }
                    .font(.caption2)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(white: 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var peakPower: Double {
        samples.map(\.totalW).max() ?? 0
    }

    private func legendDot(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).foregroundColor(.secondary)
        }
    }
}
