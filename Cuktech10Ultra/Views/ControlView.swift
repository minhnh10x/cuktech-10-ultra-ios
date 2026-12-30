import SwiftUI

struct ControlView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var showResetConfirm = false
    @State private var timerTargetPort: ChargerPort?

    private var controlsDisabled: Bool {
        !viewModel.phase.isConnected || viewModel.isPerformingCommand
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidAmbientCanvas(intensity: min(1.0, viewModel.state.totalPowerW / 120.0))

                ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    if !viewModel.phase.isConnected {
                        HStack(spacing: 10) {
                            Image(systemName: "bolt.slash.circle.fill")
                                .foregroundColor(.orange)
                                .font(.title3)
                            Text("Hãy kết nối củ sạc Cuktech 10 Ultra qua BLE để điều chỉnh thông số phần cứng.")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.78))
                            Spacer()
                        }
                        .padding(14)
                        .liquidGlass(cornerRadius: 20, tint: .orange, tintOpacity: 0.14)
                    }

                    // 1. Scene Mode
                    LiquidSectionHeader(title: "Chế độ phân bổ công suất (SIID 2.5)", icon: "sparkles")
                    AdaptiveGlassContainer(spacing: 10) {
                        VStack(spacing: 10) {
                            ForEach(SceneMode.allCases) { mode in
                                let selected = viewModel.state.sceneMode == mode
                                Button {
                                    viewModel.setSceneMode(mode)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: mode.symbolName)
                                            .font(.title3)
                                            .foregroundColor(selected ? .cyan : .white.opacity(0.55))
                                            .frame(width: 32, height: 32)
                                            .background(
                                                selected ? Color.cyan.opacity(0.22) : Color.white.opacity(0.06),
                                                in: Circle()
                                            )

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(mode.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(.white)
                                            Text(mode.subtitle)
                                                .font(.caption2)
                                                .foregroundColor(.white.opacity(0.62))
                                                .multilineTextAlignment(.leading)
                                        }

                                        Spacer()

                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(.cyan)
                                                .font(.title3)
                                        }
                                    }
                                    .padding(13)
                                    .liquidGlass(
                                        cornerRadius: 18,
                                        tint: .cyan,
                                        tintOpacity: selected ? 0.16 : 0.06,
                                        highlighted: selected,
                                        interactive: true
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(controlsDisabled)
                            }
                        }
                    }

                    // 2. Port Switches & Timers
                    LiquidSectionHeader(title: "Công tắc cổng & Hẹn giờ tự ngắt", icon: "power")
                    VStack(spacing: 0) {
                        ForEach(Array(ChargerPort.allCases.enumerated()), id: \.element.id) { idx, port in
                            let p = viewModel.state.ports[port] ?? PortTelemetry(port: port)
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(port.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text(p.delayEnabled && p.delayMinutes > 0
                                         ? "Hẹn tắt sau \(p.delayMinutes) phút"
                                         : String(format: "%.1fW • %@", p.powerW, p.protocolName))
                                        .font(.caption2)
                                        .foregroundColor(p.delayEnabled ? .orange : .white.opacity(0.60))
                                }
                                Spacer()
                                Button {
                                    timerTargetPort = port
                                } label: {
                                    Image(systemName: "timer")
                                        .font(.subheadline)
                                        .foregroundColor(p.delayEnabled ? .orange : .white.opacity(0.65))
                                        .padding(8)
                                        .background(Color.white.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(controlsDisabled)

                                Toggle("", isOn: Binding(
                                    get: { p.enabled },
                                    set: { viewModel.setPortEnabled(port, enabled: $0) }
                                ))
                                .labelsHidden()
                                .tint(.cyan)
                                .disabled(controlsDisabled)
                            }
                            .padding(.vertical, 11)

                            if idx < ChargerPort.allCases.count - 1 {
                                Divider().overlay(Color.white.opacity(0.10))
                            }
                        }

                        Divider().overlay(Color.white.opacity(0.10))

                        Toggle(isOn: Binding(
                            get: { viewModel.state.usbAAlwaysOn },
                            set: { viewModel.setUSBAAlwaysOn($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("USB-A Dòng nhỏ (Trickle Mode)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(.white)
                                Text("Duy trì dòng thấp cho tai nghe / đồng hồ, tự tắt sau 4 giờ")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.60))
                            }
                        }
                        .tint(.orange)
                        .disabled(controlsDisabled)
                        .padding(.top, 11)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.07)

                    // 3. Built-in 1.57" TFT Screen settings
                    LiquidSectionHeader(title: "Màn hình TFT 1.57 inch trên củ sạc", icon: "display")
                    VStack(spacing: 12) {
                        HStack {
                            Text("Thời gian tắt màn hình")
                                .font(.subheadline)
                                .foregroundColor(.white)
                            Spacer()
                            Picker("Thời gian tắt màn hình", selection: Binding(
                                get: { viewModel.state.screenSaveTime },
                                set: { viewModel.setScreenTimeout($0) }
                            )) {
                                ForEach(ScreenTimeout.allCases) { item in
                                    Text(item.title).tag(item)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.cyan)
                            .disabled(controlsDisabled)
                        }

                        Divider().overlay(Color.white.opacity(0.10))

                        HStack {
                            Text("Ngôn ngữ hiển thị")
                                .font(.subheadline)
                                .foregroundColor(.white)
                            Spacer()
                            Picker("Ngôn ngữ hiển thị", selection: Binding(
                                get: { viewModel.state.screenLanguage },
                                set: { viewModel.setScreenLanguage($0) }
                            )) {
                                ForEach(ScreenLanguage.allCases) { lang in
                                    Text(lang.title).tag(lang)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.cyan)
                            .disabled(controlsDisabled)
                        }

                        if viewModel.state.specV2Supported {
                            Divider().overlay(Color.white.opacity(0.10))

                            Toggle("Tự tắt màn hình sau 5 phút rảnh", isOn: Binding(
                                get: { viewModel.state.screenOffWhileIdle },
                                set: { viewModel.setScreenOffWhileIdle($0) }
                            ))
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .tint(.cyan)
                            .disabled(controlsDisabled)

                            Divider().overlay(Color.white.opacity(0.10))

                            Toggle("Khóa hướng xoay màn hình", isOn: Binding(
                                get: { viewModel.state.screenDirectionLock },
                                set: { viewModel.setScreenDirectionLock($0) }
                            ))
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .tint(.cyan)
                            .disabled(controlsDisabled)
                        }
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .blue, tintOpacity: 0.08)

                    // 4. Fast-charge protocol switches
                    if viewModel.state.specV2Supported {
                        LiquidSectionHeader(title: "Giao thức sạc nhanh theo cổng (Spec v2)", icon: "bolt.shield.fill")
                        VStack(spacing: 10) {
                            protocolToggle("USB-C1 • PD", value: viewModel.state.protocolV2.c1PD) { val in
                                viewModel.updateProtocolV2 { $0.c1PD = val }
                            }
                            protocolToggle("USB-C1 • PPS", value: viewModel.state.protocolV2.c1PPS) { val in
                                viewModel.updateProtocolV2 { $0.c1PPS = val }
                            }
                            protocolToggle("USB-C1 • UFCS", value: viewModel.state.protocolV2.c1UFCS) { val in
                                viewModel.updateProtocolV2 { $0.c1UFCS = val }
                            }
                            Divider().overlay(Color.white.opacity(0.10))
                            protocolToggle("USB-C2 • PD", value: viewModel.state.protocolV2.c2PD) { val in
                                viewModel.updateProtocolV2 { $0.c2PD = val }
                            }
                            protocolToggle("USB-C2 • PPS", value: viewModel.state.protocolV2.c2PPS) { val in
                                viewModel.updateProtocolV2 { $0.c2PPS = val }
                            }
                            protocolToggle("USB-C2 • UFCS", value: viewModel.state.protocolV2.c2UFCS) { val in
                                viewModel.updateProtocolV2 { $0.c2UFCS = val }
                            }
                            Divider().overlay(Color.white.opacity(0.10))
                            protocolToggle("USB-C3 • SCP (Huawei)", value: viewModel.state.protocolV2.c3SCP) { val in
                                viewModel.updateProtocolV2 { $0.c3SCP = val }
                            }
                            protocolToggle("USB-C3 • UFCS", value: viewModel.state.protocolV2.c3UFCS) { val in
                                viewModel.updateProtocolV2 { $0.c3UFCS = val }
                            }
                            Divider().overlay(Color.white.opacity(0.10))
                            protocolToggle("USB-A • SCP (Huawei)", value: viewModel.state.protocolV2.aSCP) { val in
                                viewModel.updateProtocolV2 { $0.aSCP = val }
                            }
                            protocolToggle("USB-A • UFCS", value: viewModel.state.protocolV2.aUFCS) { val in
                                viewModel.updateProtocolV2 { $0.aUFCS = val }
                            }
                        }
                        .padding(16)
                        .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
                    } else {
                        LiquidSectionHeader(title: "Giao thức sạc nhanh (Spec v1)", icon: "bolt.shield.fill")
                        VStack(spacing: 10) {
                            protocolToggle("Huawei SCP", value: viewModel.state.protocolV1.scp) { val in
                                viewModel.updateProtocolV1 { $0.scp = val }
                            }
                            protocolToggle("Xiaomi MiPPS", value: viewModel.state.protocolV1.miPPS) { val in
                                viewModel.updateProtocolV1 { $0.miPPS = val }
                            }
                            protocolToggle("UFCS", value: viewModel.state.protocolV1.ufcs) { val in
                                viewModel.updateProtocolV1 { $0.ufcs = val }
                            }
                        }
                        .padding(16)
                        .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
                    }

                    // 5. Hardware Info & Reset
                    LiquidSectionHeader(title: "Thông tin phần cứng & Hệ thống", icon: "cpu")
                    VStack(spacing: 12) {
                        infoRow("Model MIoT", value: viewModel.state.model)
                        Divider().overlay(Color.white.opacity(0.10))
                        infoRow("Firmware", value: viewModel.state.firmwareRevision.isEmpty ? "—" : viewModel.state.firmwareRevision)
                        Divider().overlay(Color.white.opacity(0.10))
                        infoRow("Serial", value: viewModel.state.serialNumber.isEmpty ? "—" : viewModel.state.serialNumber)
                        Divider().overlay(Color.white.opacity(0.10))

                        Toggle("Tự động cập nhật C3 & USB-A (3 giây)", isOn: $viewModel.autoPollEnabled)
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .tint(.cyan)

                        Button {
                            showResetConfirm = true
                        } label: {
                            Label("Khôi phục cài đặt mặc định (Action 2.1)", systemImage: "arrow.counterclockwise.circle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .red, prominent: false)
                        .disabled(controlsDisabled)
                        .padding(.top, 4)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.06)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            }
            .navigationTitle("Điều khiển củ sạc")
            .alert("Khôi phục mặc định?", isPresented: $showResetConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Khôi phục", role: .destructive) {
                    viewModel.resetFactorySettings()
                }
            } message: {
                Text("Tất cả chế độ công suất, màn hình, hẹn giờ và giao thức trên Cuktech 10 Ultra sẽ trở về mặc định nhà sản xuất.")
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

    private func protocolToggle(_ title: String, value: Bool, update: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(
            get: { value },
            set: { update($0) }
        ))
        .font(.subheadline)
        .foregroundColor(.white)
        .tint(.cyan)
        .disabled(controlsDisabled)
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.68))
            Spacer()
            Text(value)
                .font(.subheadline.monospaced())
                .foregroundColor(.white)
        }
    }
}
