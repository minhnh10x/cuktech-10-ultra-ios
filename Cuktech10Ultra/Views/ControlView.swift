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
            List {
                if !viewModel.phase.isConnected {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "bolt.slash.circle.fill")
                                .foregroundColor(.orange)
                            Text("Hãy kết nối củ sạc (hoặc bật Mô phỏng) để điều chỉnh thông số.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // 1. Scene Mode (Power Allocation)
                Section("Chế độ phân bổ công suất (SIID 2.5)") {
                    ForEach(SceneMode.allCases) { mode in
                        Button {
                            viewModel.setSceneMode(mode)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: mode.symbolName)
                                    .font(.title3)
                                    .foregroundColor(viewModel.state.sceneMode == mode ? .cyan : .secondary)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mode.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text(mode.subtitle)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                if viewModel.state.sceneMode == mode {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.cyan)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .disabled(controlsDisabled)
                    }
                }

                // 2. Per-port switch & timers + USB-A trickle
                Section("Công tắc cổng & Hẹn giờ tự ngắt") {
                    ForEach(ChargerPort.allCases) { port in
                        let p = viewModel.state.ports[port] ?? PortTelemetry(port: port)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(port.displayName)
                                    .font(.subheadline.weight(.semibold))
                                Text(p.delayEnabled && p.delayMinutes > 0
                                     ? "Hẹn tắt sau \(p.delayMinutes) phút"
                                     : String(format: "%.1fW • %@", p.powerW, p.protocolName))
                                    .font(.caption2)
                                    .foregroundColor(p.delayEnabled ? .orange : .secondary)
                            }
                            Spacer()
                            Button {
                                timerTargetPort = port
                            } label: {
                                Image(systemName: "timer")
                                    .foregroundColor(p.delayEnabled ? .orange : .secondary)
                                    .padding(6)
                            }
                            .buttonStyle(.borderless)
                            .disabled(controlsDisabled)

                            Toggle("", isOn: Binding(
                                get: { p.enabled },
                                set: { viewModel.setPortEnabled(port, enabled: $0) }
                            ))
                            .labelsHidden()
                            .disabled(controlsDisabled)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { viewModel.state.usbAAlwaysOn },
                        set: { viewModel.setUSBAAlwaysOn($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("USB-A Dòng nhỏ (Trickle Mode)")
                                .font(.subheadline)
                            Text("Duy trì dòng thấp cho tai nghe / đồng hồ, tự tắt sau 4 giờ")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .disabled(controlsDisabled)
                }

                // 3. Built-in 1.57" TFT Screen settings
                Section("Màn hình TFT 1.57 inch trên củ sạc") {
                    Picker("Thời gian tắt màn hình", selection: Binding(
                        get: { viewModel.state.screenSaveTime },
                        set: { viewModel.setScreenTimeout($0) }
                    )) {
                        ForEach(ScreenTimeout.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .disabled(controlsDisabled)

                    Picker("Ngôn ngữ hiển thị", selection: Binding(
                        get: { viewModel.state.screenLanguage },
                        set: { viewModel.setScreenLanguage($0) }
                    )) {
                        ForEach(ScreenLanguage.allCases) { lang in
                            Text(lang.title).tag(lang)
                        }
                    }
                    .disabled(controlsDisabled)

                    if viewModel.state.specV2Supported {
                        Toggle("Tự tắt màn hình sau 5 phút rảnh", isOn: Binding(
                            get: { viewModel.state.screenOffWhileIdle },
                            set: { viewModel.setScreenOffWhileIdle($0) }
                        ))
                        .disabled(controlsDisabled)

                        Toggle("Khóa hướng xoay màn hình", isOn: Binding(
                            get: { viewModel.state.screenDirectionLock },
                            set: { viewModel.setScreenDirectionLock($0) }
                        ))
                        .disabled(controlsDisabled)
                    }
                }

                // 4. Fast-charge protocol switches
                if viewModel.state.specV2Supported {
                    Section("Giao thức sạc nhanh theo từng cổng (Spec v2)") {
                        protocolToggle("USB-C1 • PD", value: viewModel.state.protocolV2.c1PD) { val in
                            viewModel.updateProtocolV2 { $0.c1PD = val }
                        }
                        protocolToggle("USB-C1 • PPS", value: viewModel.state.protocolV2.c1PPS) { val in
                            viewModel.updateProtocolV2 { $0.c1PPS = val }
                        }
                        protocolToggle("USB-C1 • UFCS", value: viewModel.state.protocolV2.c1UFCS) { val in
                            viewModel.updateProtocolV2 { $0.c1UFCS = val }
                        }

                        protocolToggle("USB-C2 • PD", value: viewModel.state.protocolV2.c2PD) { val in
                            viewModel.updateProtocolV2 { $0.c2PD = val }
                        }
                        protocolToggle("USB-C2 • PPS", value: viewModel.state.protocolV2.c2PPS) { val in
                            viewModel.updateProtocolV2 { $0.c2PPS = val }
                        }
                        protocolToggle("USB-C2 • UFCS", value: viewModel.state.protocolV2.c2UFCS) { val in
                            viewModel.updateProtocolV2 { $0.c2UFCS = val }
                        }

                        protocolToggle("USB-C3 • SCP (Huawei)", value: viewModel.state.protocolV2.c3SCP) { val in
                            viewModel.updateProtocolV2 { $0.c3SCP = val }
                        }
                        protocolToggle("USB-C3 • UFCS", value: viewModel.state.protocolV2.c3UFCS) { val in
                            viewModel.updateProtocolV2 { $0.c3UFCS = val }
                        }

                        protocolToggle("USB-A • SCP (Huawei)", value: viewModel.state.protocolV2.aSCP) { val in
                            viewModel.updateProtocolV2 { $0.aSCP = val }
                        }
                        protocolToggle("USB-A • UFCS", value: viewModel.state.protocolV2.aUFCS) { val in
                            viewModel.updateProtocolV2 { $0.aUFCS = val }
                        }
                    }
                } else {
                    Section("Giao thức sạc nhanh (Firmware cũ - Spec v1)") {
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
                }

                // 5. Device info & Factory reset
                Section("Thông tin phần cứng & Hệ thống") {
                    LabeledContent("Model MIoT", value: viewModel.state.model)
                    LabeledContent("Firmware", value: viewModel.state.firmwareRevision.isEmpty ? "—" : viewModel.state.firmwareRevision)
                    LabeledContent("Serial", value: viewModel.state.serialNumber.isEmpty ? "—" : viewModel.state.serialNumber)

                    Toggle("Tự động cập nhật C3 & USB-A (3 giây)", isOn: $viewModel.autoPollEnabled)

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label("Khôi phục cài đặt mặc định (Action 2.1)", systemImage: "arrow.counterclockwise.circle")
                    }
                    .disabled(controlsDisabled)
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
    }

    private func protocolToggle(_ title: String, value: Bool, update: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(
            get: { value },
            set: { update($0) }
        ))
        .disabled(controlsDisabled)
    }
}
