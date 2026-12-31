import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ControlView: View {
    @ObservedObject var viewModel: ChargerViewModel
    @State private var showResetConfirm = false
    @State private var showRenameAlert = false
    @State private var renameDraft = ""

    private var lang: AppLanguage { viewModel.appLanguage }

    private var controlsDisabled: Bool {
        !viewModel.phase.isConnected || viewModel.isPerformingCommand
    }

    var body: some View {
        ZStack {
            LiquidAmbientCanvas()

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

                    // 1. Visual Power Allocation Scenarios
                    LiquidSectionHeader(
                        title: lang.text("Chế độ phân bổ công suất", en: "Power Allocation Scenarios"),
                        icon: "sparkles"
                    )
                    AdaptiveGlassContainer(spacing: 10) {
                        VStack(spacing: 10) {
                            ForEach(SceneMode.allCases) { mode in
                                sceneModeCard(mode)
                            }
                        }
                    }

                    // 2. Built-in 1.57" TFT Screen settings (Uniform 46pt row height)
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

                    // 3. Compact Per-Port Fast-Charge Protocols
                    protocolSection

                    // 4. Device Info, App Language & Factory Reset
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
    }

    // MARK: - Visual Power Allocation Cards

    private func sceneModeCard(_ mode: SceneMode) -> some View {
        let selected = viewModel.state.sceneMode == mode

        return Button {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            viewModel.setSceneMode(mode)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: mode.symbolName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(selected ? .cyan : .white.opacity(0.62))
                        .frame(width: 36, height: 36)
                        .background(
                            selected ? Color.cyan.opacity(0.22) : Color.white.opacity(0.07),
                            in: Circle()
                        )
                        .overlay(
                            Circle().strokeBorder(
                                selected ? Color.cyan.opacity(0.50) : Color.white.opacity(0.14),
                                lineWidth: 0.8
                            )
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(mode.title(in: lang))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                        Text(mode.subtitle(in: lang))
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.66))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)

                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? .cyan : .white.opacity(0.28))
                        .font(.title3)
                }

                // Visual Port Allocation Diagram
                VStack(alignment: .leading, spacing: 7) {
                    if mode == .aiSmart {
                        HStack(spacing: 6) {
                            ForEach(ChargerPort.allCases) { port in
                                Text(shortPortCode(port))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(port.accentColor.opacity(selected ? 0.28 : 0.16), in: Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(
                                            port.accentColor.opacity(selected ? 0.65 : 0.32),
                                            lineWidth: 0.8
                                        )
                                    )
                            }
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white.opacity(0.45))
                            Text(lang.text("120W Tự động", en: "120W Auto"))
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.cyan)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer(minLength: 0)
                        }
                    } else {
                        ForEach(Array(mode.allocationRows.enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 5) {
                                ForEach(Array(row.enumerated()), id: \.offset) { index, slot in
                                    if index > 0 {
                                        Image(systemName: "plus")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundColor(.white.opacity(0.35))
                                    }
                                    scenePortChip(slot, selected: selected)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(
                    Color.white.opacity(selected ? 0.06 : 0.035),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            selected ? Color.cyan.opacity(0.24) : Color.white.opacity(0.08),
                            lineWidth: 0.7
                        )
                )
            }
            .padding(14)
            .liquidGlass(
                cornerRadius: 20,
                tint: .cyan,
                tintOpacity: selected ? 0.16 : 0.06,
                highlighted: selected,
                interactive: false
            )
        }
        .buttonStyle(.plain)
        .disabled(controlsDisabled)
    }

    private func scenePortChip(_ slot: ScenePortSlot, selected: Bool) -> some View {
        let color = slot.port.accentColor
        return HStack(spacing: 4) {
            Image(systemName: slot.deviceIcon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(color)
            Text(slot.portLabel)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(.white.opacity(selected ? 0.96 : 0.82))
            if let wattage = slot.wattage {
                Text(wattage)
                    .font(.system(size: 10, weight: .heavy).monospacedDigit())
                    .foregroundColor(color)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.80)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(color.opacity(selected ? 0.20 : 0.11), in: Capsule())
        .overlay(
            Capsule().strokeBorder(color.opacity(selected ? 0.52 : 0.26), lineWidth: 0.7)
        )
    }

    private func shortPortCode(_ port: ChargerPort) -> String {
        switch port {
        case .c1: return "C1"
        case .c2: return "C2"
        case .c3: return "C3"
        case .a: return "A"
        }
    }

    // MARK: - Compact Per-Port Protocol Section

    @ViewBuilder
    private var protocolSection: some View {
        if viewModel.state.specV2Supported {
            LiquidSectionHeader(
                title: lang.text("Giao thức sạc nhanh theo cổng", en: "Per-Port Charging Protocols"),
                icon: "bolt.shield.fill"
            )
            VStack(spacing: 0) {
                portProtocolRow(port: .c1) {
                    protocolChip("PD", enabled: viewModel.state.protocolV2.c1PD, color: ChargerPort.c1.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c1PD = val }
                    }
                    protocolChip("PPS", enabled: viewModel.state.protocolV2.c1PPS, color: ChargerPort.c1.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c1PPS = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c1UFCS, color: ChargerPort.c1.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c1UFCS = val }
                    }
                }
                Divider().overlay(Color.white.opacity(0.10))

                portProtocolRow(port: .c2) {
                    protocolChip("PD", enabled: viewModel.state.protocolV2.c2PD, color: ChargerPort.c2.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c2PD = val }
                    }
                    protocolChip("PPS", enabled: viewModel.state.protocolV2.c2PPS, color: ChargerPort.c2.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c2PPS = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c2UFCS, color: ChargerPort.c2.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c2UFCS = val }
                    }
                }
                Divider().overlay(Color.white.opacity(0.10))

                portProtocolRow(port: .c3) {
                    protocolChip("SCP", enabled: viewModel.state.protocolV2.c3SCP, color: ChargerPort.c3.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c3SCP = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c3UFCS, color: ChargerPort.c3.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.c3UFCS = val }
                    }
                }
                Divider().overlay(Color.white.opacity(0.10))

                portProtocolRow(port: .a) {
                    protocolChip("SCP", enabled: viewModel.state.protocolV2.aSCP, color: ChargerPort.a.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.aSCP = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.aUFCS, color: ChargerPort.a.accentColor) { val in
                        viewModel.updateProtocolV2 { $0.aUFCS = val }
                    }
                }

                Text(lang.text(
                    "Chạm vào từng giao thức để bật hoặc tắt nhanh cho từng cổng.",
                    en: "Tap any protocol chip to toggle it on or off for that port."
                ))
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.48))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
        } else {
            LiquidSectionHeader(
                title: lang.text("Giao thức sạc nhanh", en: "Fast-Charging Protocols"),
                icon: "bolt.shield.fill"
            )
            HStack(spacing: 10) {
                protocolChip("Huawei SCP", enabled: viewModel.state.protocolV1.scp, color: .cyan) { val in
                    viewModel.updateProtocolV1 { $0.scp = val }
                }
                protocolChip("MiPPS", enabled: viewModel.state.protocolV1.miPPS, color: .mint) { val in
                    viewModel.updateProtocolV1 { $0.miPPS = val }
                }
                protocolChip("UFCS", enabled: viewModel.state.protocolV1.ufcs, color: .purple) { val in
                    viewModel.updateProtocolV1 { $0.ufcs = val }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .liquidGlass(cornerRadius: 24, tint: .purple, tintOpacity: 0.08)
        }
    }

    private func portProtocolRow<Chips: View>(port: ChargerPort, @ViewBuilder chips: () -> Chips) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(port.accentColor)
                .frame(width: 8, height: 8)
            Text(port.displayName(in: lang))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 6)
            HStack(spacing: 6) {
                chips()
            }
        }
        .frame(minHeight: 48)
    }

    private func protocolChip(
        _ title: String,
        enabled: Bool,
        color: Color,
        onToggle: @escaping (Bool) -> Void
    ) -> some View {
        Button {
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            #endif
            onToggle(!enabled)
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(enabled ? color : Color.white.opacity(0.25))
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundColor(enabled ? .white : .white.opacity(0.45))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                enabled ? color.opacity(0.24) : Color.white.opacity(0.06),
                in: Capsule()
            )
            .overlay(
                Capsule().strokeBorder(
                    enabled ? color.opacity(0.68) : Color.white.opacity(0.14),
                    lineWidth: 0.9
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(controlsDisabled)
        .opacity(controlsDisabled ? 0.55 : 1.0)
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
