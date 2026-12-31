import SwiftUI

struct ControlView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var showResetConfirm = false
    @State private var timerTargetPort: ChargerPort?
    @State private var showRenameAlert = false
    @State private var renameDraft = ""

    private var lang: AppLanguage { viewModel.appLanguage }

    private var controlsDisabled: Bool {
        !viewModel.phase.isConnected || viewModel.isPerformingCommand
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidAmbientCanvas(intensity: min(1.0, viewModel.state.totalPowerW / 120.0))

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        LiquidPageTitle(title: lang.text("Điều khiển củ sạc", en: "Charger Control"))

                        if !viewModel.phase.isConnected {
                            HStack(spacing: 10) {
                                Image(systemName: "bolt.slash.circle.fill")
                                    .foregroundColor(.orange)
                                    .font(.title3)
                                Text(lang.text(
                                    "Hãy kết nối củ sạc qua Bluetooth để điều chỉnh các thông số phần cứng.",
                                    en: "Connect to your charger over Bluetooth to adjust hardware settings."
                                ))
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.78))
                                Spacer()
                            }
                            .padding(14)
                            .liquidGlass(cornerRadius: 20, tint: .orange, tintOpacity: 0.14)
                        }

                        // 1. Scene Mode (Official Mi Home Scenarios)
                        LiquidSectionHeader(
                            title: lang.text("Chế độ phân bổ công suất", en: "Power Allocation Scenarios"),
                            icon: "sparkles"
                        )
                        AdaptiveGlassContainer(spacing: 10) {
                            VStack(spacing: 10) {
                                ForEach(SceneMode.allCases) { mode in
                                    let selected = viewModel.state.sceneMode == mode
                                    let highlights = mode.allocationHighlights(in: lang)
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
                                                    Text(mode.title(in: lang))
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundColor(.white)
                                                    Text(mode.subtitle(in: lang))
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

                                            if !highlights.isEmpty {
                                                VStack(alignment: .leading, spacing: 4) {
                                                    ForEach(highlights, id: \.self) { line in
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

                        // 2. Port Switches & Timers (Symmetric top/bottom 16pt padding)
                        LiquidSectionHeader(
                            title: lang.text("Công tắc cổng & Hẹn giờ tự ngắt", en: "Port Switches & Auto Power-Off"),
                            icon: "power"
                        )
                        VStack(spacing: 0) {
                            ForEach(ChargerPort.allCases) { port in
                                let p = viewModel.state.ports[port] ?? PortTelemetry(port: port)
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(port.displayName(in: lang))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white)
                                        Text(p.delayEnabled && p.delayMinutes > 0
                                             ? lang.text(
                                                "Hẹn tắt sau \(CuktechCodec.formatTimerVerbose(p.delayMinutes, in: .vietnamese))",
                                                en: "Turns off in \(CuktechCodec.formatTimerVerbose(p.delayMinutes, in: .english))"
                                             )
                                             : "\(CuktechCodec.formatMetric(p.powerW, decimals: 1))W • \(p.protocolName == "NONE" ? lang.text("Chờ tải", en: "Idle") : p.protocolName)")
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

                                Divider().overlay(Color.white.opacity(0.10))
                            }

                            Toggle(isOn: Binding(
                                get: { viewModel.state.usbAAlwaysOn },
                                set: { viewModel.setUSBAAlwaysOn($0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lang.text("Sạc dòng nhỏ Cổng A", en: "Port A Trickle Charging"))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                    Text(lang.text(
                                        "Giữ Cổng A hoạt động trong 4 giờ cho tai nghe, đồng hồ",
                                        en: "Keep Port A active for 4 hours for earbuds & watches"
                                    ))
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.60))
                                }
                            }
                            .tint(.orange)
                            .disabled(controlsDisabled)
                            .padding(.vertical, 10)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.07)

                        // 3. Built-in 1.57" TFT Screen settings (Uniform 46pt row height)
                        LiquidSectionHeader(
                            title: lang.text("Màn hình TFT 1.57 inch trên củ sạc", en: "Built-in 1.57-inch TFT Screen"),
                            icon: "display"
                        )
                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                Text(lang.text("Thời gian sáng màn hình", en: "Screen On Time"))
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                Spacer()
                                Menu {
                                    ForEach(ScreenTimeout.allCases) { item in
                                        Button {
                                            viewModel.setScreenTimeout(item)
                                        } label: {
                                            if viewModel.state.screenSaveTime == item {
                                                Label(item.title(in: lang), systemImage: "checkmark")
                                            } else {
                                                Text(item.title(in: lang))
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(viewModel.state.screenSaveTime.title(in: lang))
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
                                Text(lang.text("Ngôn ngữ hiển thị", en: "Display Language"))
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                Spacer()
                                Menu {
                                    ForEach(ScreenLanguage.allCases) { screenLang in
                                        Button {
                                            viewModel.setScreenLanguage(screenLang)
                                        } label: {
                                            if viewModel.state.screenLanguage == screenLang {
                                                Label(screenLang.title(in: lang), systemImage: "checkmark")
                                            } else {
                                                Text(screenLang.title(in: lang))
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(viewModel.state.screenLanguage.title(in: lang))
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

                                Toggle(lang.text("Tự tắt sau 5 phút không tải", en: "Auto Screen Off (5 mins idle)"), isOn: Binding(
                                    get: { viewModel.state.screenOffWhileIdle },
                                    set: { viewModel.setScreenOffWhileIdle($0) }
                                ))
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .tint(.cyan)
                                .disabled(controlsDisabled)
                                .frame(minHeight: 46)

                                Divider().overlay(Color.white.opacity(0.10))

                                Toggle(lang.text("Khóa xoay màn hình", en: "Screen Orientation Lock"), isOn: Binding(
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
                            LiquidSectionHeader(
                                title: lang.text("Giao thức sạc nhanh theo cổng", en: "Per-Port Charging Protocols"),
                                icon: "bolt.shield.fill"
                            )
                            VStack(spacing: 0) {
                                protocolToggle("\(ChargerPort.c1.displayName(in: lang)) • PD", value: viewModel.state.protocolV2.c1PD) { val in
                                    viewModel.updateProtocolV2 { $0.c1PD = val }
                                }
                                protocolToggle("\(ChargerPort.c1.displayName(in: lang)) • PPS", value: viewModel.state.protocolV2.c1PPS) { val in
                                    viewModel.updateProtocolV2 { $0.c1PPS = val }
                                }
                                protocolToggle("\(ChargerPort.c1.displayName(in: lang)) • UFCS", value: viewModel.state.protocolV2.c1UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c1UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10)).padding(.vertical, 4)
                                protocolToggle("\(ChargerPort.c2.displayName(in: lang)) • PD", value: viewModel.state.protocolV2.c2PD) { val in
                                    viewModel.updateProtocolV2 { $0.c2PD = val }
                                }
                                protocolToggle("\(ChargerPort.c2.displayName(in: lang)) • PPS", value: viewModel.state.protocolV2.c2PPS) { val in
                                    viewModel.updateProtocolV2 { $0.c2PPS = val }
                                }
                                protocolToggle("\(ChargerPort.c2.displayName(in: lang)) • UFCS", value: viewModel.state.protocolV2.c2UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c2UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10)).padding(.vertical, 4)
                                protocolToggle("\(ChargerPort.c3.displayName(in: lang)) • SCP (Huawei)", value: viewModel.state.protocolV2.c3SCP) { val in
                                    viewModel.updateProtocolV2 { $0.c3SCP = val }
                                }
                                protocolToggle("\(ChargerPort.c3.displayName(in: lang)) • UFCS", value: viewModel.state.protocolV2.c3UFCS) { val in
                                    viewModel.updateProtocolV2 { $0.c3UFCS = val }
                                }
                                Divider().overlay(Color.white.opacity(0.10)).padding(.vertical, 4)
                                protocolToggle("\(ChargerPort.a.displayName(in: lang)) • SCP (Huawei)", value: viewModel.state.protocolV2.aSCP) { val in
                                    viewModel.updateProtocolV2 { $0.aSCP = val }
                                }
                                protocolToggle("\(ChargerPort.a.displayName(in: lang)) • UFCS", value: viewModel.state.protocolV2.aUFCS) { val in
                                    viewModel.updateProtocolV2 { $0.aUFCS = val }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
                        } else {
                            LiquidSectionHeader(
                                title: lang.text("Giao thức sạc nhanh", en: "Fast-Charging Protocols"),
                                icon: "bolt.shield.fill"
                            )
                            VStack(spacing: 0) {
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
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
                        }

                        // 5. Device Info, App Language & Reset
                        LiquidSectionHeader(
                            title: lang.text("Thông tin củ sạc & Tùy chọn", en: "Charger Info & Preferences"),
                            icon: "cpu"
                        )
                        VStack(spacing: 0) {
                            HStack(spacing: 8) {
                                Text(lang.text("Tên củ sạc", en: "Charger Name"))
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
                                    Text(lang.text("Đổi tên", en: "Rename"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(.cyan)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.cyan.opacity(0.16), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(minHeight: 46)

                            Divider().overlay(Color.white.opacity(0.10))

                            HStack(spacing: 12) {
                                Text(lang.text("Ngôn ngữ ứng dụng", en: "App Language"))
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(0.68))
                                Spacer()
                                Menu {
                                    ForEach(AppLanguage.allCases) { option in
                                        Button {
                                            viewModel.appLanguage = option
                                        } label: {
                                            if viewModel.appLanguage == option {
                                                Label(option.displayName, systemImage: "checkmark")
                                            } else {
                                                Text(option.displayName)
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(viewModel.appLanguage.displayName)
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
                            }
                            .frame(minHeight: 46)

                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow(lang.text("Model MIoT", en: "MIoT Model"), value: viewModel.state.model)
                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow("Firmware", value: viewModel.state.firmwareRevision.isEmpty ? "—" : viewModel.state.firmwareRevision)
                            Divider().overlay(Color.white.opacity(0.10))
                            infoRow(lang.text("Số sê-ri", en: "Serial Number"), value: viewModel.state.serialNumber.isEmpty ? "—" : viewModel.state.serialNumber)

                            Button {
                                showResetConfirm = true
                            } label: {
                                Label(lang.text("Khôi phục cài đặt mặc định", en: "Restore Factory Defaults"), systemImage: "arrow.counterclockwise.circle")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                            .adaptiveGlassButton(tint: .red, prominent: false)
                            .disabled(controlsDisabled)
                            .padding(.top, 12)
                            .padding(.bottom, 10)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.06)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert(lang.text("Đổi tên củ sạc", en: "Rename Charger"), isPresented: $showRenameAlert) {
                TextField(lang.text("Nhập tên hiển thị...", en: "Enter display name..."), text: $renameDraft)
                Button(lang.text("Hủy", en: "Cancel"), role: .cancel) {}
                Button(lang.text("Lưu", en: "Save")) {
                    viewModel.renameCharger(renameDraft)
                }
            } message: {
                Text(lang.text(
                    "Tên này sẽ hiển thị trên màn hình chính và các thông báo kết nối.",
                    en: "This name will appear on the home screen and connection alerts."
                ))
            }
            .alert(lang.text("Khôi phục mặc định?", en: "Restore Factory Defaults?"), isPresented: $showResetConfirm) {
                Button(lang.text("Hủy", en: "Cancel"), role: .cancel) {}
                Button(lang.text("Khôi phục", en: "Restore"), role: .destructive) {
                    viewModel.resetFactorySettings()
                }
            } message: {
                Text(lang.text(
                    "Tất cả chế độ công suất, màn hình, hẹn giờ và giao thức trên củ sạc sẽ trở về mặc định nhà sản xuất.",
                    en: "All power allocation modes, screen settings, timers, and protocol switches on the charger will be reset to factory defaults."
                ))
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
                .presentationDetents([.height(430)])
                .presentationDragIndicator(.visible)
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
        .frame(minHeight: 42)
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
        .frame(minHeight: 44)
    }
}
