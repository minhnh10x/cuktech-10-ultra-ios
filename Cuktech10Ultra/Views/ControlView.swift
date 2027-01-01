import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ControlView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
    @ObservedObject var viewModel: ChargerViewModel
    @State private var showResetConfirm = false
    @State private var showRenameAlert = false
    @State private var renameDraft = ""

    private var lang: AppLanguage { viewModel.appLanguage }
    private var theme: LiquidTheme { LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle) }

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
                                .foregroundColor(theme.orangeStatus)
                                .font(.title3)
                            Text(lang.text(
                                "Hãy kết nối củ sạc qua Bluetooth để điều chỉnh các thông số phần cứng.",
                                en: "Connect to your charger over Bluetooth to adjust hardware settings."
                            ))
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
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
                                .foregroundColor(theme.textPrimary)
                            Spacer()
                            Menu {
                                Picker("", selection: Binding(
                                    get: { viewModel.state.screenSaveTime },
                                    set: { viewModel.setScreenTimeout($0) }
                                )) {
                                    ForEach(ScreenTimeout.allCases) { item in
                                        Text(item.title(in: lang)).tag(item)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(viewModel.state.screenSaveTime.title(in: lang))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(theme.textPrimary)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(theme.accent)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(theme.surfaceFill, in: Capsule())
                            }
                            .disabled(controlsDisabled)
                        }
                        .frame(minHeight: 46)

                        Divider().overlay(theme.divider)

                        HStack(spacing: 12) {
                            Text(lang.text("Ngôn ngữ hiển thị", en: "Display Language"))
                                .font(.subheadline)
                                .foregroundColor(theme.textPrimary)
                            Spacer()
                            Menu {
                                Picker("", selection: Binding(
                                    get: { viewModel.state.screenLanguage },
                                    set: { viewModel.setScreenLanguage($0) }
                                )) {
                                    ForEach(ScreenLanguage.allCases) { screenLang in
                                        Text(screenLang.title(in: lang)).tag(screenLang)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(viewModel.state.screenLanguage.title(in: lang))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(theme.textPrimary)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(theme.accent)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(theme.surfaceFill, in: Capsule())
                            }
                            .disabled(controlsDisabled)
                        }
                        .frame(minHeight: 46)

                        if viewModel.state.specV2Supported {
                            Divider().overlay(theme.divider)

                            Toggle(lang.text("Tự tắt sau 5 phút không tải", en: "Auto Screen Off (5 mins idle)"), isOn: Binding(
                                get: { viewModel.state.screenOffWhileIdle },
                                set: { viewModel.setScreenOffWhileIdle($0) }
                            ))
                            .font(.subheadline)
                            .foregroundColor(theme.textPrimary)
                            .tint(theme.accent)
                            .disabled(controlsDisabled)
                            .frame(minHeight: 46)

                            Divider().overlay(theme.divider)

                            Toggle(lang.text("Khóa xoay màn hình", en: "Screen Orientation Lock"), isOn: Binding(
                                get: { viewModel.state.screenDirectionLock },
                                set: { viewModel.setScreenDirectionLock($0) }
                            ))
                            .font(.subheadline)
                            .foregroundColor(theme.textPrimary)
                            .tint(theme.accent)
                            .disabled(controlsDisabled)
                            .frame(minHeight: 46)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .liquidGlass(cornerRadius: 24, tint: .blue, tintOpacity: 0.08)

                    // 3. Compact Per-Port Fast-Charge Protocols
                    protocolSection

                    // 4. Device Info, Appearance, App Language, Auto-Connect & Factory Reset
                    LiquidSectionHeader(
                        title: lang.text("Thông tin củ sạc & Tùy chọn", en: "Charger Info & Preferences"),
                        icon: "cpu"
                    )
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Text(lang.text("Tên củ sạc", en: "Charger Name"))
                                .font(.subheadline)
                                .foregroundColor(theme.textSecondary)
                            Spacer()
                            Text(viewModel.displayChargerName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(1)
                            Button {
                                renameDraft = viewModel.displayChargerName
                                showRenameAlert = true
                            } label: {
                                Text(lang.text("Đổi tên", en: "Rename"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(theme.accent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(theme.accent.opacity(theme.isDark ? 0.16 : 0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(minHeight: 46)

                        Divider().overlay(theme.divider)

                        // UI Style Selector (Liquid Glass vs Material 3 Expressive Flat)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(lang.text("Phong cách giao diện", en: "Interface Style"))
                                .font(.subheadline)
                                .foregroundColor(theme.textSecondary)

                            HStack(spacing: 6) {
                                ForEach(AppUIStyle.allCases) { style in
                                    let active = viewModel.appUIStyle == style
                                    Button {
                                        #if canImport(UIKit)
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        #endif
                                        withAnimation(.easeInOut(duration: 0.22)) {
                                            viewModel.appUIStyle = style
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: style.symbolName)
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(style.title(in: lang))
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                        .foregroundColor(active ? .white : theme.textPrimary.opacity(0.82))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(
                                            active
                                                ? theme.accent.opacity(theme.isDark ? (theme.isFlat ? 0.85 : 0.50) : 0.92)
                                                : Color.clear,
                                            in: Capsule()
                                        )
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(4)
                            .background(theme.surfaceFill, in: Capsule())
                            .overlay(Capsule().strokeBorder(theme.surfaceBorder, lineWidth: 0.7))
                        }
                        .padding(.vertical, 10)

                        Divider().overlay(theme.divider)

                        // Appearance Mode Selector (Light / Dark / System)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(lang.text("Chế độ màu", en: "Color Mode"))
                                .font(.subheadline)
                                .foregroundColor(theme.textSecondary)

                            HStack(spacing: 6) {
                                ForEach(AppAppearance.allCases) { mode in
                                    let active = viewModel.appAppearance == mode
                                    Button {
                                        #if canImport(UIKit)
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        #endif
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            viewModel.appAppearance = mode
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: mode.symbolName)
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(mode.title(in: lang))
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.82)
                                        }
                                        .foregroundColor(active ? .white : theme.textPrimary.opacity(0.82))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(
                                            active
                                                ? theme.accent.opacity(theme.isDark ? (theme.isFlat ? 0.85 : 0.50) : 0.92)
                                                : Color.clear,
                                            in: Capsule()
                                        )
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(4)
                            .background(theme.surfaceFill, in: Capsule())
                            .overlay(Capsule().strokeBorder(theme.surfaceBorder, lineWidth: 0.7))
                        }
                        .padding(.vertical, 10)

                        Divider().overlay(theme.divider)

                        HStack(spacing: 12) {
                            Text(lang.text("Ngôn ngữ ứng dụng", en: "App Language"))
                                .font(.subheadline)
                                .foregroundColor(theme.textSecondary)
                            Spacer()
                            Menu {
                                Picker("", selection: $viewModel.appLanguage) {
                                    ForEach(AppLanguage.allCases) { option in
                                        Text(option.displayName).tag(option)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(viewModel.appLanguage.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(theme.textPrimary)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(theme.accent)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(theme.surfaceFill, in: Capsule())
                            }
                        }
                        .frame(minHeight: 46)

                        Divider().overlay(theme.divider)

                        Toggle(isOn: $viewModel.autoConnectOnLaunch) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lang.text("Tự động kết nối khi mở app", en: "Auto-Connect on Launch"))
                                    .font(.subheadline)
                                    .foregroundColor(theme.textPrimary)
                                Text(lang.text(
                                    "Tự động kết nối củ sạc nếu khả dụng khi mở ứng dụng",
                                    en: "Automatically connect when opening the app if nearby"
                                ))
                                    .font(.caption2)
                                    .foregroundColor(theme.textSecondary)
                            }
                        }
                        .tint(theme.accent)
                        .padding(.vertical, 8)

                        Divider().overlay(theme.divider)
                        infoRow(lang.text("Mã sản phẩm", en: "Model"), value: viewModel.state.model)
                        Divider().overlay(theme.divider)
                        infoRow("Firmware", value: viewModel.state.firmwareRevision.isEmpty ? "—" : viewModel.state.firmwareRevision)
                        Divider().overlay(theme.divider)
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
                    .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.06)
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
                        .foregroundColor(selected ? theme.accent : theme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(
                            selected ? theme.accent.opacity(theme.isDark ? 0.22 : 0.14) : theme.surfaceFill,
                            in: Circle()
                        )
                        .overlay(
                            Circle().strokeBorder(
                                selected ? theme.accent.opacity(0.50) : theme.surfaceBorder,
                                lineWidth: 0.8
                            )
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(mode.title(in: lang))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        Text(mode.subtitle(in: lang))
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 6)

                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? theme.accent : theme.textMuted)
                        .font(.title3)
                }

                // Visual Port Allocation Diagram
                VStack(alignment: .leading, spacing: 7) {
                    if mode == .aiSmart {
                        HStack(spacing: 6) {
                            ForEach(ChargerPort.allCases) { port in
                                let portColor = theme.portColor(port)
                                Text(shortPortCode(port))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(theme.isDark ? .white : portColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(portColor.opacity(selected ? (theme.isDark ? 0.28 : 0.16) : (theme.isDark ? 0.16 : 0.10)), in: Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(
                                            portColor.opacity(selected ? 0.65 : 0.34),
                                            lineWidth: 0.8
                                        )
                                    )
                            }
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(theme.textMuted)
                            Text(lang.text("120W Tự động", en: "120W Auto"))
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(theme.accent)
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
                                            .foregroundColor(theme.textMuted)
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
                    selected ? theme.surfaceFill : theme.surfaceSubtle,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            selected ? theme.accent.opacity(0.28) : theme.divider,
                            lineWidth: 0.7
                        )
                )
            }
            .padding(14)
            .liquidGlass(
                cornerRadius: 20,
                tint: theme.accent,
                tintOpacity: selected ? 0.16 : 0.06,
                highlighted: selected,
                interactive: false
            )
        }
        .buttonStyle(.plain)
        .disabled(controlsDisabled)
    }

    private func scenePortChip(_ slot: ScenePortSlot, selected: Bool) -> some View {
        let color = theme.portColor(slot.port)
        return HStack(spacing: 4) {
            Image(systemName: slot.deviceIcon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(color)
            Text(slot.portLabel)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(selected ? theme.textPrimary : theme.textSecondary)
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
        .background(color.opacity(selected ? (theme.isDark ? 0.20 : 0.13) : (theme.isDark ? 0.11 : 0.08)), in: Capsule())
        .overlay(
            Capsule().strokeBorder(color.opacity(selected ? 0.52 : 0.28), lineWidth: 0.7)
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
                    protocolChip("PD", enabled: viewModel.state.protocolV2.c1PD, color: theme.portColor(.c1)) { val in
                        viewModel.updateProtocolV2 { $0.c1PD = val }
                    }
                    protocolChip("PPS", enabled: viewModel.state.protocolV2.c1PPS, color: theme.portColor(.c1)) { val in
                        viewModel.updateProtocolV2 { $0.c1PPS = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c1UFCS, color: theme.portColor(.c1)) { val in
                        viewModel.updateProtocolV2 { $0.c1UFCS = val }
                    }
                }
                Divider().overlay(theme.divider)

                portProtocolRow(port: .c2) {
                    protocolChip("PD", enabled: viewModel.state.protocolV2.c2PD, color: theme.portColor(.c2)) { val in
                        viewModel.updateProtocolV2 { $0.c2PD = val }
                    }
                    protocolChip("PPS", enabled: viewModel.state.protocolV2.c2PPS, color: theme.portColor(.c2)) { val in
                        viewModel.updateProtocolV2 { $0.c2PPS = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c2UFCS, color: theme.portColor(.c2)) { val in
                        viewModel.updateProtocolV2 { $0.c2UFCS = val }
                    }
                }
                Divider().overlay(theme.divider)

                portProtocolRow(port: .c3) {
                    protocolChip("SCP", enabled: viewModel.state.protocolV2.c3SCP, color: theme.portColor(.c3)) { val in
                        viewModel.updateProtocolV2 { $0.c3SCP = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.c3UFCS, color: theme.portColor(.c3)) { val in
                        viewModel.updateProtocolV2 { $0.c3UFCS = val }
                    }
                }
                Divider().overlay(theme.divider)

                portProtocolRow(port: .a) {
                    protocolChip("SCP", enabled: viewModel.state.protocolV2.aSCP, color: theme.portColor(.a)) { val in
                        viewModel.updateProtocolV2 { $0.aSCP = val }
                    }
                    protocolChip("UFCS", enabled: viewModel.state.protocolV2.aUFCS, color: theme.portColor(.a)) { val in
                        viewModel.updateProtocolV2 { $0.aUFCS = val }
                    }
                }

                Text(lang.text(
                    "Chạm vào từng giao thức để bật hoặc tắt nhanh cho từng cổng.",
                    en: "Tap any protocol chip to toggle it on or off for that port."
                ))
                    .font(.caption2)
                    .foregroundColor(theme.textMuted)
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
                protocolChip("Huawei SCP", enabled: viewModel.state.protocolV1.scp, color: theme.portColor(.c1)) { val in
                    viewModel.updateProtocolV1 { $0.scp = val }
                }
                protocolChip("MiPPS", enabled: viewModel.state.protocolV1.miPPS, color: theme.portColor(.c2)) { val in
                    viewModel.updateProtocolV1 { $0.miPPS = val }
                }
                protocolChip("UFCS", enabled: viewModel.state.protocolV1.ufcs, color: theme.portColor(.c3)) { val in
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
                .fill(theme.portColor(port))
                .frame(width: 8, height: 8)
            Text(port.displayName(in: lang))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(theme.textPrimary)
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
                    .fill(enabled ? color : theme.textMuted.opacity(0.6))
                    .frame(width: 6, height: 6)
                Text(title)
                    .font(.caption2.weight(.bold))
                    .foregroundColor(enabled ? (theme.isDark ? .white : color) : theme.textMuted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                enabled ? color.opacity(theme.isDark ? 0.24 : 0.14) : theme.surfaceFill,
                in: Capsule()
            )
            .overlay(
                Capsule().strokeBorder(
                    enabled ? color.opacity(theme.isDark ? 0.68 : 0.45) : theme.surfaceBorder,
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
                .foregroundColor(theme.textSecondary)
            Spacer()
            Text(value)
                .font(.subheadline.monospaced())
                .foregroundColor(theme.textPrimary)
        }
        .frame(minHeight: 44)
    }
}
