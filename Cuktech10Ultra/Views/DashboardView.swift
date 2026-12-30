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
            ZStack {
                LiquidAmbientCanvas(intensity: min(1.0, viewModel.state.totalPowerW / 120.0))

                ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    heroPowerCard

                    if viewModel.state.connected && viewModel.state.needsWatchdogFirmwareUpdate {
                        firmwareSafetyBanner
                    }

                    if case .error(let msg) = viewModel.phase {
                        errorBanner(msg)
                    }

                    if !viewModel.phase.isConnected && !viewModel.hasConfiguredToken {
                        onboardingGlassCard
                    }

                    LiquidSectionHeader(title: "4 cổng sạc thời gian thực", icon: "bolt.batteryblock.fill")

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

                    PowerChartView(samples: viewModel.powerHistory)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 112)
            }
            }
            .navigationTitle("CUKTECH 10 Ultra")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    connectionBadge
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if viewModel.phase.isConnected {
                        HStack(spacing: 10) {
                            Button {
                                viewModel.refreshAll()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.14)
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
                                Image(systemName: "ellipsis")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.14)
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
        .background(Color.clear)
    }

    // MARK: - Subviews

    private var connectionBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 8, height: 8)
                .shadow(color: statusDotColor.opacity(0.85), radius: 5)
            Text(statusShortText)
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.88))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .liquidGlassCapsule(tint: statusDotColor, tintOpacity: 0.14)
    }

    private var statusDotColor: Color {
        switch viewModel.phase {
        case .connected: return .green
        case .connecting: return .yellow
        case .disconnected: return .gray
        case .error: return .red
        }
    }

    private var statusShortText: String {
        switch viewModel.phase {
        case .connected: return "BLE Trực tiếp"
        case .connecting: return "Đang nối..."
        case .disconnected: return "Chưa kết nối"
        case .error: return "Lỗi BLE"
        }
    }

    private var heroPowerCard: some View {
        let total = viewModel.state.totalPowerW
        let progress = min(1.0, max(0.0, total / 120.0))

        return VStack(spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("TỔNG CÔNG SUẤT ĐẦU RA")
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundColor(.white.opacity(0.62))

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(String(format: "%.1f", total))
                            .font(.system(size: 52, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.white, Color.cyan.opacity(0.88)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        Text("/ 120 W")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(.white.opacity(0.55))
                    }

                    HStack(spacing: 8) {
                        Label(viewModel.state.sceneMode.title, systemImage: viewModel.state.sceneMode.symbolName)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.cyan)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.cyan.opacity(0.16), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.38), lineWidth: 0.7))

                        if !viewModel.state.firmwareRevision.isEmpty {
                            Text("FW \(viewModel.state.firmwareRevision)")
                                .font(.caption2.monospaced())
                                .foregroundColor(.white.opacity(0.68))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                }

                Spacer()

                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.04))
                    Circle()
                        .stroke(Color.white.opacity(0.10), lineWidth: 10)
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
                        .shadow(color: Color.cyan.opacity(0.6), radius: 8)
                        .animation(.easeOut(duration: 0.35), value: progress)

                    VStack(spacing: 2) {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundColor(.white)
                        Text(String(format: "%.2f Wh", viewModel.state.totalSessionEnergyWh))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.62))
                    }
                }
                .frame(width: 90, height: 90)
            }

            // Connect / Disconnect Liquid Glass action bar
            HStack(spacing: 10) {
                if viewModel.phase.isConnected {
                    Button {
                        viewModel.disconnect()
                    } label: {
                        Label("Ngắt kết nối BLE", systemImage: "bolt.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .red, prominent: false))
                } else if viewModel.phase.isBusy {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(.cyan)
                        if case .connecting(let msg) = viewModel.phase {
                            Text(msg)
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .liquidGlassCapsule(tint: .cyan, tintOpacity: 0.14)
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
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, prominent: true))
                }
            }
        }
        .padding(18)
        .liquidGlass(cornerRadius: 28, tint: .cyan, tintOpacity: 0.10, highlighted: viewModel.phase.isConnected)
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
                Text("Bản firmware từ 2.1.2_0079 trở lên khắc phục lỗi treo chip giao thức gây xuất áp cao bất thường. Hãy ngắt BLE ở đây và cập nhật OTA trong app Mi Home (vùng Trung Quốc).")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.75))
            }
        }
        .padding(14)
        .liquidGlass(cornerRadius: 20, tint: .orange, tintOpacity: 0.14, highlighted: true)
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
        .padding(14)
        .liquidGlass(cornerRadius: 20, tint: .red, tintOpacity: 0.16, highlighted: true)
    }

    private var onboardingGlassCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Kết nối lần đầu với củ sạc nội địa", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
            Text("Vào tab Thiết bị để lấy 12-byte BLE Token từ tài khoản Mi Home (vùng Trung Quốc CN) một lần duy nhất. Sau khi lưu, ứng dụng kết nối 100% offline qua Bluetooth.")
                .font(.caption)
                .foregroundColor(.white.opacity(0.72))

            Button {
                selectedTab = 2
            } label: {
                Label("Đi tới thiết lập thiết bị", systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, prominent: false))
        }
        .padding(16)
        .liquidGlass(cornerRadius: 22, tint: .blue, tintOpacity: 0.09)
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
            ZStack {
                LiquidAmbientCanvas(intensity: 0.35)

                VStack(spacing: 16) {
                    VStack(spacing: 14) {
                        Stepper(value: $selectedMinutes, in: 0...1440, step: 15) {
                            HStack {
                                Text("Thời gian tự ngắt")
                                    .foregroundColor(.white)
                                Spacer()
                                Text(selectedMinutes == 0 ? "Tắt hẹn giờ" : "\(selectedMinutes) phút")
                                    .foregroundColor(.cyan)
                                    .fontWeight(.bold)
                            }
                        }

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(presets, id: \.self) { min in
                                Button {
                                    selectedMinutes = min
                                } label: {
                                    Text(min == 0 ? "Tắt" : "\(min)p")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            selectedMinutes == min ? Color.cyan.opacity(0.45) : Color.white.opacity(0.08),
                                            in: Capsule()
                                        )
                                        .overlay(
                                            Capsule().strokeBorder(
                                                selectedMinutes == min ? Color.white.opacity(0.6) : Color.white.opacity(0.15),
                                                lineWidth: 0.8
                                            )
                                        )
                                        .foregroundColor(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.08)

                    Button {
                        onSave(selectedMinutes)
                    } label: {
                        Text("Lưu hẹn giờ \(port.displayName)")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tint: .cyan, prominent: true))

                    Spacer()
                }
                .padding(16)
            }
            .navigationTitle("Hẹn giờ \(port.displayName)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
