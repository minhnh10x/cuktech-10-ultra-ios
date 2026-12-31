import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct DashboardView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @Binding var selectedTab: Int
    @State private var timerTargetPort: ChargerPort?

    private var lang: AppLanguage { viewModel.appLanguage }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        ZStack {
            LiquidAmbientCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    LiquidPageTitle(title: viewModel.displayChargerName)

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

                    LiquidSectionHeader(
                        title: lang.text("4 cổng sạc thời gian thực", en: "4 Real-Time Charging Ports"),
                        icon: "bolt.batteryblock.fill"
                    )

                    AdaptiveGlassContainer(spacing: 12) {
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
                    }

                    trickleChargingCard

                    PowerChartView(samples: viewModel.powerHistory)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .sheet(item: $timerTargetPort) { port in
            PortTimerSheet(
                port: port,
                currentMinutes: viewModel.state.ports[port]?.delayMinutes ?? 0,
                language: viewModel.appLanguage,
                onSave: { minutes in
                    viewModel.setPortTimer(port, minutes: minutes)
                    timerTargetPort = nil
                }
            )
            .presentationDetents([.height(390)])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Subviews

    private var heroPowerCard: some View {
        let total = viewModel.state.totalPowerW
        let progress = min(1.0, max(0.0, total / 120.0))

        return VStack(spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(lang.text("TỔNG CÔNG SUẤT ĐẦU RA", en: "TOTAL OUTPUT POWER"))
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundColor(.white.opacity(0.62))

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(CuktechCodec.formatMetric(total, decimals: 1))
                            .font(.system(size: 50, weight: .heavy, design: .rounded))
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
                        Label(viewModel.state.sceneMode.title(in: lang), systemImage: viewModel.state.sceneMode.symbolName)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.cyan)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.cyan.opacity(0.18), in: Capsule())

                        if !viewModel.state.firmwareRevision.isEmpty {
                            Text("FW \(viewModel.state.firmwareRevision)")
                                .font(.caption2.monospaced())
                                .foregroundColor(.white.opacity(0.72))
                                .lineLimit(1)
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
                        .animation(.easeOut(duration: 0.28), value: progress)

                    VStack(spacing: 2) {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundColor(.white)
                        Text("\(CuktechCodec.formatMetric(viewModel.state.totalSessionEnergyWh, decimals: 2)) Wh")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
                .frame(width: 88, height: 88)
            }

            if viewModel.phase.isConnected {
                AdaptiveGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            viewModel.refreshAll()
                        } label: {
                            Label(lang.text("Đồng bộ dữ liệu", en: "Sync Data"), systemImage: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .cyan, prominent: false)
                        .disabled(viewModel.isPerformingCommand)

                        Button {
                            viewModel.disconnect()
                        } label: {
                            Label(lang.text("Ngắt kết nối", en: "Disconnect"), systemImage: "bolt.slash.fill")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .red, prominent: false)
                    }
                }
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
                .padding(.vertical, 12)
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
                        viewModel.hasConfiguredToken
                            ? lang.text("Kết nối \(viewModel.displayChargerName)", en: "Connect \(viewModel.displayChargerName)")
                            : lang.text("Thiết lập BLE Token", en: "Set Up BLE Token"),
                        systemImage: viewModel.hasConfiguredToken ? "bolt.horizontal.fill" : "key.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButton(tint: .cyan, prominent: true)
            }
        }
        .padding(18)
        .liquidGlass(cornerRadius: 28, tint: .cyan, tintOpacity: 0.10, highlighted: viewModel.phase.isConnected)
    }

    private var trickleChargingCard: some View {
        let isOn = viewModel.state.usbAAlwaysOn
        return HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(isOn ? ChargerPort.a.accentColor : .white.opacity(0.60))
                .frame(width: 38, height: 38)
                .background(
                    isOn ? ChargerPort.a.accentColor.opacity(0.22) : Color.white.opacity(0.07),
                    in: Circle()
                )
                .overlay(
                    Circle().strokeBorder(
                        isOn ? ChargerPort.a.accentColor.opacity(0.45) : Color.white.opacity(0.14),
                        lineWidth: 0.8
                    )
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(lang.text("Sạc nhỏ giọt", en: "Trickle Charging"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                    Text(ChargerPort.a.displayName(in: lang))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(ChargerPort.a.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(ChargerPort.a.accentColor.opacity(0.18), in: Capsule())
                }
                Text(lang.text(
                    "Duy trì nguồn 4 giờ cho tai nghe, đồng hồ thông minh",
                    en: "Keep Port A active for 4 hours for earbuds & watches"
                ))
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.64))
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            Toggle("", isOn: Binding(
                get: { viewModel.state.usbAAlwaysOn },
                set: { viewModel.setUSBAAlwaysOn($0) }
            ))
            .labelsHidden()
            .tint(ChargerPort.a.accentColor)
            .disabled(!viewModel.phase.isConnected || viewModel.isPerformingCommand)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .liquidGlass(
            cornerRadius: 22,
            tint: ChargerPort.a.accentColor,
            tintOpacity: isOn ? 0.14 : 0.06,
            highlighted: isOn
        )
    }

    private var firmwareSafetyBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text(lang.text(
                    "Khuyến nghị cập nhật Firmware (hiện tại: \(viewModel.state.firmwareRevision))",
                    en: "Firmware Update Recommended (current: \(viewModel.state.firmwareRevision))"
                ))
                    .font(.caption.weight(.bold))
                    .foregroundColor(.orange)
                Text(lang.text(
                    "Bản firmware từ 2.1.2_0079 trở lên khắc phục lỗi treo chip giao thức gây xuất áp cao bất thường. Hãy ngắt BLE ở đây và cập nhật OTA trong app Mi Home (vùng Trung Quốc).",
                    en: "Firmware 2.1.2_0079+ fixes a protocol-chip watchdog bug. Disconnect BLE here and update OTA in the Mi Home app (China region)."
                ))
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.78))
            }
        }
        .padding(14)
        .liquidGlass(cornerRadius: 20, tint: .orange, tintOpacity: 0.16, highlighted: true)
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
        .liquidGlass(cornerRadius: 20, tint: .red, tintOpacity: 0.18, highlighted: true)
    }

    private var onboardingGlassCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(lang.text("Kết nối lần đầu với củ sạc nội địa", en: "First-Time Charger Setup"), systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
            Text(lang.text(
                "Vào tab Thiết bị để lấy 12-byte BLE Token từ tài khoản Mi Home (vùng Trung Quốc CN) một lần duy nhất. Sau khi lưu, ứng dụng kết nối 100% offline qua Bluetooth.",
                en: "Go to the Device tab to fetch your 12-byte BLE Token from Xiaomi Cloud (China region) once. Once saved, the app connects 100% offline over Bluetooth."
            ))
                .font(.caption)
                .foregroundColor(.white.opacity(0.74))

            Button {
                selectedTab = 2
            } label: {
                Label(lang.text("Đi tới thiết lập thiết bị", en: "Go to Device Setup"), systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .adaptiveGlassButton(tint: .cyan, prominent: false)
        }
        .padding(16)
        .liquidGlass(cornerRadius: 22, tint: .blue, tintOpacity: 0.10)
    }
}

// MARK: - Port Timer Picker Sheet (Lightweight, 120fps presentation without NavigationStack)

struct PortTimerSheet: View {
    let port: ChargerPort
    let currentMinutes: Int
    let language: AppLanguage
    let onSave: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedHours: Int
    @State private var selectedMinutes: Int
    @State private var wheelSyncID: Int = 0

    private static let hourLabels: [String] = (0..<24).map { String(format: "%02d", $0) }
    private static let minuteLabels: [String] = (0..<60).map { String(format: "%02d", $0) }

    private var presets: [(label: String, minutes: Int)] {
        if language == .english {
            return [
                ("Off", 0),
                ("15m", 15),
                ("30m", 30),
                ("1h", 60),
                ("2h", 120),
                ("4h", 240),
                ("8h", 480),
                ("12h", 720),
            ]
        } else {
            return [
                ("Tắt", 0),
                ("15p", 15),
                ("30p", 30),
                ("1 giờ", 60),
                ("2 giờ", 120),
                ("4 giờ", 240),
                ("8 giờ", 480),
                ("12 giờ", 720),
            ]
        }
    }

    init(port: ChargerPort, currentMinutes: Int, language: AppLanguage = .vietnamese, onSave: @escaping (Int) -> Void) {
        self.port = port
        self.currentMinutes = currentMinutes
        self.language = language
        self.onSave = onSave
        let clamped = max(0, min(1439, currentMinutes))
        _selectedHours = State(initialValue: clamped / 60)
        _selectedMinutes = State(initialValue: clamped % 60)
    }

    private var totalMinutes: Int {
        selectedHours * 60 + selectedMinutes
    }

    private func applyPreset(_ minutes: Int) {
        selectedHours = minutes / 60
        selectedMinutes = minutes % 60
        wheelSyncID &+= 1
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.09, blue: 0.16),
                    Color(red: 0.02, green: 0.04, blue: 0.08),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                // Lightweight custom header (avoids NavigationStack presentation lag)
                HStack(spacing: 8) {
                    Circle()
                        .fill(port.accentColor)
                        .frame(width: 9, height: 9)
                    Text(language.text(
                        "Hẹn giờ \(port.displayName(in: language))",
                        en: "\(port.displayName(in: language)) Timer"
                    ))
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(CuktechCodec.formatTimerVerbose(totalMinutes, in: language))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundColor(totalMinutes > 0 ? port.accentColor : .white.opacity(0.60))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            totalMinutes > 0 ? port.accentColor.opacity(0.18) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
                .padding(.top, 16)

                VStack(spacing: 10) {
                    // Dual wheel pickers bounded strictly so UIPickerView never steals taps from presets
                    HStack(spacing: 0) {
                        HStack(spacing: 2) {
                            Picker(language.text("Giờ", en: "Hours"), selection: $selectedHours) {
                                ForEach(0..<24, id: \.self) { hour in
                                    Text(Self.hourLabels[hour])
                                        .font(.title2.weight(.semibold).monospacedDigit())
                                        .foregroundColor(.white)
                                        .tag(hour)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)
                            .clipped()

                            Text(language.text("giờ", en: "h"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.cyan)
                                .fixedSize()
                                .padding(.trailing, 8)
                        }

                        HStack(spacing: 2) {
                            Picker(language.text("Phút", en: "Minutes"), selection: $selectedMinutes) {
                                ForEach(0..<60, id: \.self) { minute in
                                    Text(Self.minuteLabels[minute])
                                        .font(.title2.weight(.semibold).monospacedDigit())
                                        .foregroundColor(.white)
                                        .tag(minute)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)
                            .clipped()

                            Text(language.text("phút", en: "min"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.cyan)
                                .fixedSize()
                                .padding(.trailing, 4)
                        }
                    }
                    .id("timer-wheel-\(wheelSyncID)")
                    .frame(height: 136)
                    .clipped()
                    .contentShape(Rectangle())
                    .zIndex(0)

                    // Quick preset buttons (explicit hit area & higher zIndex above UIPickerView)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(presets, id: \.minutes) { preset in
                            let isSelected = totalMinutes == preset.minutes
                            Button {
                                applyPreset(preset.minutes)
                            } label: {
                                Text(preset.label)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        isSelected ? Color.cyan.opacity(0.45) : Color.white.opacity(0.10),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            isSelected ? Color.cyan.opacity(0.90) : Color.white.opacity(0.22),
                                            lineWidth: 0.9
                                        )
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .zIndex(10)
                }
                .padding(14)
                .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.08)

                AdaptiveGlassContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Text(language.text("Hủy", en: "Cancel"))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .white, prominent: false)

                        Button {
                            onSave(totalMinutes)
                        } label: {
                            Text(language.text("Lưu hẹn giờ", en: "Save Timer"))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .cyan, prominent: true)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}
