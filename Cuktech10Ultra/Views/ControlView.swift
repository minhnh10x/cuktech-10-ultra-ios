import SwiftUI

struct ControlView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var showResetConfirm = false
    @State private var timerTargetPort: ChargerPort?
    @State private var showRenameAlert = false
    @State private var renameDraft = ""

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
                                Text("Hãy kết nối củ sạc qua Bluetooth để điều chỉnh các thông số phần cứng.")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.78))
                                Spacer()
                            }
                            .padding(14)
                            .liquidGlass(cornerRadius: 20, tint: .orange, tintOpacity: 0.14)
                        }

                        // 1. Scene Mode (Official Mi Home Scenarios)
                        LiquidSectionHeader(title: "Chế độ phân bổ công suất", icon: "sparkles")
                        AdaptiveGlassContainer(spacing: 10) {
                            VStack(spacing: 10) {
                                ForEach(SceneMode.allCases) { mode in
                                    let selected = viewModel.state.sceneMode == mode
                                    Button {
                                        viewModel.setSceneMode(mode)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack(spacing: 12) {
                                                Image(systemName: mode.symbolName)
                                                    .font(.title3)
                                                    .foregroundColor(selected ? .cyan : .white.opacity(0.55))
                                                    .frame(width: 34, height: 34)
                                                    .background(
                                                        selected ? Color.cyan.opacity(0.22) : Color.white.opacity(0.06),
                                                        in: Circle()
                                                    )

                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(mode.title)
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundColor(.white)
                                                    Text(mode.subtitle)
                                                        .font(.caption2)
                                                        .foregroundColor(.white.opacity(0.66))
                                                        .multilineTextAlignment(.leading)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }

                                                Spacer(minLength: 6)

                                                if selected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundColor(.cyan)
                                                        .font(.title3)
                                                }
                                            }

                                            if !mode.allocationHighlights.isEmpty {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    ForEach(mode.allocationHighlights, id: \.self) { line in
                                                        HStack(spacing: 6) {
                                                            Circle()
                                                                .fill(selected ? Color.cyan.opacity(0.85) : Color.white.opacity(0.35))
                                                                .frame(width: 4, height: 4)
                                                            Text(line)
                                                                .font(.system(size: 11, weight: .medium))
                                                                .foregroundColor(.white.opacity(selected ? 0.85 : 0.62))
                                                                .lineLimit(1)
                                                                .minimumScaleFactor(0.82)
                                                        }
                                                    }
                                                }
                                                .padding(.leading, 46)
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
                                             ? "Hẹn tắt sau \(CuktechCodec.formatTimerVerbose(p.delayMinutes))"
                                             : String(format: "%.1fW • %@", p.powerW, p.protocolName == "NONE" ? "Chờ tải" : p.protocolName))
                                            .font(.caption2)
                                            .foregroundColor(p.delayEnabled && p.delayMinutes > 0 ? .orange : .white.opacity(0.60))
                                    }
                                    Spacer()
                                    Button {
                                        timerTargetPort = port
                                    } label: {
                                        Image(systemName: "timer")
                                            .font(.subheadline)
                                            .foregroundColor(p.delayEnabled && p.delayMinutes > 0 ? .orange : .white.opacity(0.65))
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
                                .padding(.vertical, 10)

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
                                    Text("Sạc dòng nhỏ Cổng A")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                    Text("Giữ Cổng A hoạt động trong 4 giờ cho tai nghe, đồng hồ")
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

                        // 3. Built-in 1.57" TFT Screen settings (Uniform 44pt row height)
                        LiquidSectionHeader(title: "Màn hình TFT 1.57 inch trên củ sạc", icon: "display")
                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                Text("Thời gian sáng màn hình")
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                Spacer()
                                Menu {
                                    ForEach(ScreenTimeout.allCases) { item in
                                        Button {
                                            viewModel.setScreenTimeout(item)
                                        } label: {
                                            if viewModel.state.screenSaveTime == item {
                                                Label(item.title, systemImage: "checkmark")
                                            } else {
                                                Text(item.title)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(viewModel.state.screenSaveTime.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.white.opacity(0.90))
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.cyan)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                                }
                                .disabled(controlsDisabled)
                            }
                            .frame(minHeight: 46)

                            Divider().overlay(Color.white.opacity(0.10))

                            HStack(spacing: 12) {
                                Text("Ngôn ngữ hiển thị")
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                Spacer()
                                Menu {
                                    ForEach(ScreenLanguage.allCases) { lang in
                                        Button {
                                            viewModel.setScreenLanguage(lang)
                                        } label: {
                                            if viewModel.state.screenLanguage == lang {
                                                Label(lang.title, systemImage: "checkmark")
                                            } else {
                                                Text(lang.title)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(viewModel.state.screenLanguage.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.white.opacity(0.90))
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.cyan)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                                }
                                .disabled(controlsDisabled)
                            }
                            .frame(minHeight: 46)

                            if viewModel.state.specV2Supported {
                                Divider().overlay(Color.white.opacity(0.10))

                                Toggle("Tự tắt sau 5 phút không tải", isOn: Binding(
                                    get: { viewModel.state.screenOffWhileIdle },
                                    set: { viewModel.setScreenOffWhileIdle($0) }
                                ))
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .tint(.cyan)
                                .disabled(controlsDisabled)
                                .frame(minHeight: 46)

                                Divider().overlay(Color.white.opacity(0.10))

                                Toggle("Khóa xoay màn hình", isOn: Binding(
                                    get: { viewModel.state.screenDirectionLock },
                                    set: { viewModel.setScreenDirectionLock($0) }
                                ))
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .tint(.cyan)
                                .disabled(controlsDisabled)
                                .frame(minHeight: 46)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .liquidGlass(cornerRadius: 24, tint: .blue, tintOpacity: 0.08)

                        // 4. Fast-charge protocol switches
                        if viewModel.state.specV2Supported {
                            LiquidSectionHeader(title: "Giao thức sạc nhanh theo cổng", icon: "bolt.shield.fill")
                            VStack(spacing: 10) {
                                protocolToggle("Cổng C1 • PD", value: viewModel.state.protocolV2.c1PD) { val in
                                    viewModel.updateProtocolV2 { $0.c1PD = val }
                                }
                                protocolToggle("Cổng C1 • PPS", value: viewModel.state.protocolV2.c1PPS) { val in
                                    viewModel.updateProtocolV2 { $0.c1PPS = val }
                                }
                                protocolToggle("Cổng C1 • UFCS", value: viewModel.state.protocolV2.c1UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c1UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10))
                                protocolToggle("Cổng C2 • PD", value: viewModel.state.protocolV2.c2PD) { val in
                                    viewModel.updateProtocolV2 { $0.c2PD = val }
                                }
                                protocolToggle("Cổng C2 • PPS", value: viewModel.state.protocolV2.c2PPS) { val in
                                    viewModel.updateProtocolV2 { $0.c2PPS = val }
                                }
                                protocolToggle("Cổng C2 • UFCS", value: viewModel.state.protocolV2.c2UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c2UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10))
                                protocolToggle("Cổng C3 • SCP (Huawei)", value: viewModel.state.protocolV2.c3SCP) { val in
                                    viewModel.updateProtocolV2 { $0.c3SCP = val }
                                }
                                protocolToggle("Cổng C3 • UFCS", value: viewModel.state.protocolV2.c3UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c3UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10))
                                protocolToggle("Cổng A • SCP (Huawei)", value: viewModel.state.protocolV2.aSCP) { val in
                                    viewModel.updateProtocolV2 { $0.aSCP = val }
                                }
                                protocolToggle("Cổng A • UFCS", value: viewModel.state.protocolV2.aUFCS) { val in
                                    viewModel.updateProtocolV2 { $0.aUFCS = val }
                                }
                            }
                            .padding(16)
                            .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
                        } else {
                            LiquidSectionHeader(title: "Giao thức sạc nhanh", icon: "bolt.shield.fill")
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

                        // 5. Device Info, App Preferences & Reset
                        LiquidSectionHeader(title: "Thông tin củ sạc & Tùy chọn", icon: "cpu")
                        VStack(spacing: 12) {
                            HStack(spacing: 8) {
                                Text("Tên củ sạc")
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(0.68))
                                Spacer()
                                Text(viewModel.displayChargerName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Button {
                                    renameDraft = viewModel.displayChargerName
                                    showRenameAlert = true
                                } label: {
                                    Text("Đổi tên")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(.cyan)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.cyan.opacity(0.16), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow("Model MIoT", value: viewModel.state.model)
                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow("Firmware", value: viewModel.state.firmwareRevision.isEmpty ? "—" : viewModel.state.firmwareRevision)
                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow("Số sê-ri", value: viewModel.state.serialNumber.isEmpty ? "—" : viewModel.state.serialNumber)
                            Divider().overlay(Color.white.opacity(0.10))

                            Toggle(isOn: $viewModel.keepScreenAwake) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Giữ màn hình iPhone luôn bật")
                                        .font(.subheadline)
                                        .foregroundColor(.white)
                                    Text("Ngăn màn hình tự khóa khi đang theo dõi công suất sạc")
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.58))
                                }
                            }
                            .tint(.cyan)

                            Divider().overlay(Color.white.opacity(0.10))

                            Toggle("Tự động cập nhật Cổng C3 & Cổng A (3 giây)", isOn: $viewModel.autoPollEnabled)
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .tint(.cyan)

                            Button {
                                showResetConfirm = true
                            } label: {
                                Label("Khôi phục cài đặt mặc định", systemImage: "arrow.counterclockwise.circle")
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
            .alert("Đổi tên củ sạc", isPresented: $showRenameAlert) {
                TextField("Nhập tên hiển thị...", text: $renameDraft)
                Button("Hủy", role: .cancel) {}
                Button("Lưu") {
                    viewModel.renameCharger(renameDraft)
                }
            } message: {
                Text("Tên này sẽ hiển thị trên màn hình chính và các thông báo kết nối.")
            }
            .alert("Khôi phục mặc định?", isPresented: $showResetConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Khôi phục", role: .destructive) {
                    viewModel.resetFactorySettings()
                }
            } message: {
                Text("Tất cả chế độ công suất, màn hình, hẹn giờ và giao thức trên củ sạc sẽ trở về mặc định nhà sản xuất.")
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
                .presentationDetents([.fraction(0.68), .large])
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
