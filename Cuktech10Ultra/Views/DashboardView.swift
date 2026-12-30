import SwiftUI

struct DashboardView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @Binding var selectedTab: Int
    @State private var timerTargetPort: ChargerPort?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroPowerCard

                    if viewModel.state.connected && viewModel.state.needsWatchdogFirmwareUpdate {
                        firmwareSafetyBanner
                    }

                    if case .error(let msg) = viewModel.phase {
                        errorBanner(msg)
                    }

                    if !viewModel.phase.isConnected {
                        quickStartCard
                    }

                    // 4-port telemetry grid
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(ChargerPort.allCases) { port in
                            let telemetry = viewModel.state.ports[port] ?? PortTelemetry(port: port)
                            PortCardView(
                                telemetry: telemetry,
                                isConnected: viewModel.phase.isConnected,
                                isBusy: viewModel.isPerformingCommand,
                                onToggle: { enabled in
                                    viewModel.setPortEnabled(port, enabled: enabled)
                                },
                                onTapTimer: {
                                    timerTargetPort = port
                                }
                            )
                        }
                    }

                    // Real-time power chart
                    PowerChartView(samples: viewModel.powerHistory)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("CUKTECH 10 Ultra")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    connectionBadge
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        if viewModel.phase.isConnected {
                            Button {
                                viewModel.refreshAll()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .disabled(viewModel.isPerformingCommand)

                            Menu {
                                Button {
                                    viewModel.resetSessionEnergy()
                                } label: {
                                    Label("Đặt lại Wh & biểu đồ", systemImage: "arrow.counterclockwise")
                                }
                                Button(role: .destructive) {
                                    viewModel.disconnect()
                                } label: {
                                    Label("Ngắt kết nối BLE", systemImage: "bolt.slash.fill")
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                        }
                    }
                }
            }
            .sheet(item: $timerTargetPort) { port in
                PortTimerSheet(
                    port: port,
                    currentMinutes: viewModel.state.ports[port]?.delayMinutes ?? 0,
                    onSave: { minutes in
                        viewModel.setPortTimer(port, minutes: minutes)
                        timerTargetPort = nil
                    }
                )
                .presentationDetents([.medium])
            }
        }
    }

    // MARK: - Subviews

    private var connectionBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 8, height: 8)
            Text(statusShortText)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(white: 0.14), in: Capsule())
    }

    private var statusDotColor: Color {
        switch viewModel.phase {
        case .connected: return viewModel.state.mockMode ? .orange : .green
        case .connecting: return .yellow
        case .disconnected: return .gray
        case .error: return .red
        }
    }

    private var statusShortText: String {
        switch viewModel.phase {
        case .connected: return viewModel.state.mockMode ? "Mô phỏng" : "BLE Trực tiếp"
        case .connecting: return "Đang nối..."
        case .disconnected: return "Chưa kết nối"
        case .error: return "Lỗi BLE"
        }
    }

    private var heroPowerCard: some View {
        let total = viewModel.state.totalPowerW
        let progress = min(1.0, max(0.0, total / 120.0))

        return VStack(spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TỔNG CÔNG SUẤT ĐẦU RA")
                        .font(.caption.weight(.bold))
                        .tracking(1.1)
                        .foregroundColor(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(String(format: "%.1f", total))
                            .font(.system(size: 48, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.white)
                        Text("/ 120 W")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(.secondary)
                    }

                    HStack(spacing: 12) {
                        Label(viewModel.state.sceneMode.title, systemImage: viewModel.state.sceneMode.symbolName)
                            .font(.caption.weight(.medium))
                            .foregroundColor(.cyan)

                        if !viewModel.state.firmwareRevision.isEmpty {
                            Text("FW \(viewModel.state.firmwareRevision)")
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            AngularGradient(
                                colors: [Color.cyan, Color.blue, Color.mint, Color.cyan],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.35), value: progress)

                    VStack(spacing: 2) {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundColor(.white)
                        Text(String(format: "%.2f Wh", viewModel.state.totalSessionEnergyWh))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 84, height: 84)
            }

            // Connect / Disconnect action row
            HStack(spacing: 10) {
                if viewModel.phase.isConnected {
                    Button {
                        viewModel.disconnect()
                    } label: {
                        Label("Ngắt kết nối", systemImage: "bolt.slash")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                } else if viewModel.phase.isBusy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(.cyan)
                        if case .connecting(let msg) = viewModel.phase {
                            Text(msg)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                } else {
                    Button {
                        if viewModel.hasConfiguredToken {
                            viewModel.connectRealDevice()
                        } else {
                            selectedTab = 2
                        }
                    } label: {
                        Label(
                            viewModel.hasConfiguredToken ? "Kết nối Cuktech 10 Ultra" : "Thiết lập BLE Token",
                            systemImage: viewModel.hasConfiguredToken ? "bolt.horizontal.fill" : "key.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.14, blue: 0.20), Color(white: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.cyan.opacity(0.28), lineWidth: 1)
        )
    }

    private var firmwareSafetyBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text("Khuyến nghị cập nhật Firmware (hiện tại: \(viewModel.state.firmwareRevision))")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.orange)
                Text("Bản firmware mới từ 2.1.2_0079 trở lên khắc phục lỗi treo chip giao thức gây xuất áp cao bất thường. Hãy ngắt BLE ở đây và cập nhật OTA trong app Mi Home (vùng Trung Quốc).")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orange.opacity(0.35), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundColor(.red)
            Text(message)
                .font(.caption)
                .foregroundColor(.white)
            Spacer()
        }
        .padding(12)
        .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.red.opacity(0.4), lineWidth: 1))
    }

    private var quickStartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Chưa kết nối củ sạc thật?")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
            Text("Bạn có thể đăng nhập QR Mi Home CN trong tab Thiết bị để lấy BLE Token một lần duy nhất (sau đó 100% offline), hoặc dùng thử ngay Chế độ Mô phỏng.")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(spacing: 10) {
                Button {
                    selectedTab = 2
                } label: {
                    Label("Mở Thiết bị", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.cyan)

                Button {
                    viewModel.connectDemoMock()
                } label: {
                    Label("Chạy Mô phỏng", systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.orange)
            }
        }
        .padding(14)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

// MARK: - Port Timer Picker Sheet

struct PortTimerSheet: View {
    let port: ChargerPort
    let currentMinutes: Int
    let onSave: (Int) -> Void

    @State private var selectedMinutes: Int
    private let presets = [0, 30, 60, 90, 120, 180, 240, 360]

    init(port: ChargerPort, currentMinutes: Int, onSave: @escaping (Int) -> Void) {
        self.port = port
        self.currentMinutes = currentMinutes
        self.onSave = onSave
        _selectedMinutes = State(initialValue: currentMinutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Hẹn giờ tự ngắt cổng \(port.displayName)") {
                    Stepper(value: $selectedMinutes, in: 0...1440, step: 15) {
                        HStack {
                            Text("Thời gian")
                            Spacer()
                            Text(selectedMinutes == 0 ? "Tắt hẹn giờ" : "\(selectedMinutes) phút")
                                .foregroundColor(.cyan)
                                .fontWeight(.semibold)
                        }
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                        ForEach(presets, id: \.self) { min in
                            Button {
                                selectedMinutes = min
                            } label: {
                                Text(min == 0 ? "Tắt" : "\(min)p")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        selectedMinutes == min ? Color.cyan : Color(white: 0.18),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                    .foregroundColor(selectedMinutes == min ? .black : .white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Hẹn giờ \(port.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(selectedMinutes)
                    }
                }
            }
        }
    }
}
