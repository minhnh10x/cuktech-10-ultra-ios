import SwiftUI

struct DeviceSetupView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
    @ObservedObject var viewModel: ChargerViewModel

    @State private var nameInput: String = ""
    @State private var macInput: String = ""
    @State private var tokenInput: String = ""
    @State private var showTokenText: Bool = false
    @State private var showQRLoginSheet: Bool = false
    @State private var showOfflinePairingSheet: Bool = false
    @State private var showClearConfirm: Bool = false

    private var lang: AppLanguage { viewModel.appLanguage }
    private var theme: LiquidTheme { LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle) }

    var body: some View {
        ZStack {
            LiquidAmbientCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    LiquidPageTitle(title: lang.text("Kết nối thiết bị", en: "Device Connection"))

                    // 1. Visual Device Status & Quick Mi Home Sign-In
                    deviceStatusHeroCard

                    // 2. Find Nearby Chargers via Bluetooth (Clean, Jargon-Free)
                    LiquidSectionHeader(
                        title: lang.text("Tìm củ sạc qua Bluetooth", en: "Find Nearby Chargers"),
                        icon: "antenna.radiowaves.left.and.right"
                    )
                    bluetoothScannerCard

                    // 3. Charger Connection Credentials & Save / Connect Controls
                    LiquidSectionHeader(
                        title: lang.text("Cấu hình kết nối củ sạc", en: "Charger Connection Setup"),
                        icon: "key.fill"
                    )
                    credentialsCard

                    // 4. Clear Saved Connection Data
                    Button {
                        showClearConfirm = true
                    } label: {
                        Label(
                            lang.text("Xóa thông tin kết nối đã lưu", en: "Clear Saved Connection Info"),
                            systemImage: "trash"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .adaptiveGlassButton(tint: .red, prominent: false)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            nameInput = viewModel.displayChargerName
            macInput = viewModel.profile.mac
            tokenInput = viewModel.bleTokenHex
        }
        .onChange(of: viewModel.profile.name) { _ in
            nameInput = viewModel.displayChargerName
        }
        .onDisappear {
            viewModel.stopScan()
        }
        .sheet(isPresented: $showQRLoginSheet) {
            XiaomiQRLoginSheet(language: viewModel.appLanguage) { importedDevice in
                viewModel.importFromCloudDevice(importedDevice)
                nameInput = viewModel.displayChargerName
                macInput = viewModel.profile.mac
                tokenInput = viewModel.bleTokenHex
                showQRLoginSheet = false
            }
        }
        .sheet(isPresented: $showOfflinePairingSheet) {
            OfflinePairingSheet(
                language: viewModel.appLanguage,
                targetPeripheralUUID: UUID(uuidString: viewModel.profile.peripheralUUID),
                targetMAC: viewModel.profile.mac.isEmpty ? nil : viewModel.profile.mac,
                targetDisplayName: viewModel.displayChargerName,
                onPrepareTransport: {
                    await viewModel.prepareForOfflinePairing()
                },
                onSuccess: { result, shouldConnect in
                    viewModel.importFromOfflinePairing(result, autoConnect: shouldConnect)
                    nameInput = viewModel.displayChargerName
                    macInput = viewModel.profile.mac
                    tokenInput = viewModel.bleTokenHex
                }
            )
        }
        .alert(lang.text("Xóa thông tin kết nối?", en: "Clear Connection Info?"), isPresented: $showClearConfirm) {
            Button(lang.text("Hủy", en: "Cancel"), role: .cancel) {}
            Button(lang.text("Xóa", en: "Clear"), role: .destructive) {
                viewModel.clearSavedCredentials()
                nameInput = viewModel.displayChargerName
                macInput = ""
                tokenInput = ""
            }
        } message: {
            Text(lang.text(
                "Tên củ sạc, địa chỉ MAC và mã kết nối đã lưu trên máy sẽ bị xóa.",
                en: "Saved charger name, MAC address, and pairing key will be removed from this device."
            ))
        }
    }

    // MARK: - 1. Hero Status & Mi Home Quick Fetch Card

    private var deviceStatusHeroCard: some View {
        let statusInfo = connectionBadgeInfo

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: viewModel.phase.isConnected ? "bolt.batteryblock.fill" : "bolt.horizontal.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(statusInfo.color)
                    .frame(width: 48, height: 48)
                    .background(statusInfo.color.opacity(theme.isDark ? 0.18 : 0.13), in: Circle())
                    .overlay(Circle().strokeBorder(statusInfo.color.opacity(0.40), lineWidth: 0.9))

                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.displayChargerName)
                        .font(.headline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusInfo.color)
                            .frame(width: 7, height: 7)
                        Text(statusInfo.label)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(statusInfo.color)
                        if !viewModel.profile.mac.isEmpty {
                            Text("•")
                                .font(.caption2)
                                .foregroundColor(theme.textMuted)
                            Text(viewModel.profile.mac)
                                .font(.caption2.monospaced())
                                .foregroundColor(theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 4)
            }

            Divider().overlay(theme.divider)

            // One-time Xiaomi Cloud (Mi Home) Login Row
            Button {
                showQRLoginSheet = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.accent)
                        .frame(width: 38, height: 38)
                        .background(theme.accent.opacity(theme.isDark ? 0.16 : 0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.text("Lấy mã kết nối qua Mi Home", en: "Fetch Pairing Key via Mi Home"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.textPrimary)
                        Text(lang.text(
                            "Đăng nhập 1 lần để tự lấy mã, sau đó dùng hoàn toàn ngoại tuyến",
                            en: "Sign in once to fetch your key, then run 100% offline"
                        ))
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider().overlay(theme.divider)

            // Direct Offline Pairing Row (No Mi Home account required)
            Button {
                showOfflinePairingSheet = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "bolt.shield.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(theme.greenStatus)
                        .frame(width: 38, height: 38)
                        .background(theme.greenStatus.opacity(theme.isDark ? 0.16 : 0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(lang.text("Ghép đôi trực tiếp (Không cần Mi Home)", en: "Direct Pairing (No Mi Home)"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                            Text("BETA")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(theme.orangeStatus.opacity(theme.isDark ? 0.24 : 0.16), in: Capsule())
                                .foregroundColor(theme.orangeStatus)
                        }
                        Text(lang.text(
                            "Tự tạo mã kết nối qua Bluetooth sau khi reset củ sạc 5 giây",
                            en: "Pair over Bluetooth locally after a 5s charger reset"
                        ))
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundColor(theme.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .liquidGlass(
            cornerRadius: 24,
            tint: statusInfo.color,
            tintOpacity: 0.09,
            highlighted: viewModel.phase.isConnected || !viewModel.hasConfiguredToken
        )
    }

    private var connectionBadgeInfo: (label: String, color: Color) {
        if viewModel.phase.isConnected {
            return (lang.text("Đã kết nối", en: "Connected"), theme.greenStatus)
        } else if viewModel.phase.isBusy {
            return (lang.text("Đang kết nối...", en: "Connecting..."), theme.accent)
        } else if viewModel.hasConfiguredToken {
            return (lang.text("Sẵn sàng kết nối", en: "Ready to Connect"), theme.accent)
        } else {
            return (lang.text("Chưa thiết lập", en: "Not Configured"), theme.orangeStatus)
        }
    }

    // MARK: - 2. Bluetooth Scanner Card

    private var bluetoothScannerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if viewModel.isScanning {
                    viewModel.stopScan()
                } else {
                    viewModel.startScan()
                }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isScanning {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                    }
                    Text(viewModel.isScanning
                         ? lang.text("Dừng quét Bluetooth", en: "Stop Bluetooth Scan")
                         : lang.text("Quét tìm củ sạc xung quanh", en: "Scan for Nearby Chargers"))
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 20)
            }
            .adaptiveGlassButton(tint: viewModel.isScanning ? .red : theme.accent, prominent: true)

            if let scanErr = viewModel.scanError {
                Text(scanErr)
                    .font(.caption)
                    .foregroundColor(theme.redStatus)
            }

            if !viewModel.discoveredChargers.isEmpty {
                AdaptiveGlassContainer(spacing: 10) {
                    VStack(spacing: 10) {
                        ForEach(viewModel.discoveredChargers) { item in
                            let isSelected = viewModel.profile.peripheralUUID == item.id.uuidString
                            Button {
                                viewModel.selectDiscoveredCharger(item)
                                macInput = viewModel.profile.mac
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.likelyCuktech10Ultra ? "bolt.batteryblock.fill" : "wave.3.right")
                                        .foregroundColor(item.likelyCuktech10Ultra ? theme.accent : theme.textSecondary)
                                        .font(.title3)
                                        .frame(width: 34, height: 34)
                                        .background(
                                            item.likelyCuktech10Ultra ? theme.accent.opacity(theme.isDark ? 0.16 : 0.12) : theme.surfaceFill,
                                            in: Circle()
                                        )

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(theme.textPrimary)
                                                .lineLimit(1)
                                            if item.likelyCuktech10Ultra {
                                                Text("Cuktech 10 Ultra")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(theme.accent.opacity(theme.isDark ? 0.24 : 0.14), in: Capsule())
                                                    .foregroundColor(theme.accent)
                                            }
                                            if item.isOSConnected {
                                                Text(lang.text("Đang kết nối", en: "Connected"))
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(theme.greenStatus.opacity(theme.isDark ? 0.24 : 0.14), in: Capsule())
                                                    .foregroundColor(theme.greenStatus)
                                            }
                                        }
                                        HStack(spacing: 8) {
                                            if let mac = item.mac {
                                                Text(mac)
                                            }
                                            if !item.isOSConnected {
                                                Label("\(item.rssi) dBm", systemImage: signalIcon(for: item.rssi))
                                            }
                                        }
                                        .font(.caption2.monospaced())
                                        .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(theme.greenStatus)
                                            .font(.title3)
                                    }
                                }
                                .padding(12)
                                .liquidGlass(
                                    cornerRadius: 16,
                                    tint: isSelected ? theme.greenStatus : theme.accent,
                                    tintOpacity: isSelected ? 0.16 : 0.06,
                                    highlighted: isSelected,
                                    interactive: false
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Text(lang.text(
                "Củ sạc chỉ hỗ trợ 1 kết nối Bluetooth tại một thời điểm. Nếu không tìm thấy, hãy đóng hoàn toàn app Mi Home hoặc rút điện 3 giây rồi cắm lại.",
                en: "The charger allows only 1 active Bluetooth connection at a time. If not found, close Mi Home or unplug the charger for 3 seconds."
            ))
                .font(.caption2)
                .foregroundColor(theme.textMuted)
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.07)
    }

    // MARK: - 3. Credentials & Connect Actions Card

    private var credentialsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(lang.text("Tên hiển thị củ sạc", en: "Charger Display Name"))
                    .font(.caption2)
                    .foregroundColor(theme.textSecondary)
                TextField("CUKTECH 10 Ultra", text: $nameInput)
                    .font(.subheadline)
                    .foregroundColor(theme.textPrimary)
                    .padding(12)
                    .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(lang.text(
                    "Địa chỉ MAC Bluetooth (tự điền khi quét hoặc lấy từ Mi Home)",
                    en: "Bluetooth MAC Address (auto-filled from scan or Mi Home)"
                ))
                    .font(.caption2)
                    .foregroundColor(theme.textSecondary)
                TextField("AA:BB:CC:DD:EE:FF", text: $macInput)
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundColor(theme.textPrimary)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(lang.text("Mã kết nối Bluetooth (24 ký tự)", en: "Bluetooth Pairing Key (24 chars)"))
                        .font(.caption2)
                        .foregroundColor(theme.textSecondary)
                    Spacer()
                    Button(showTokenText ? lang.text("Ẩn", en: "Hide") : lang.text("Hiện", en: "Show")) {
                        showTokenText.toggle()
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(theme.accent)
                }
                Group {
                    if showTokenText {
                        TextField("0123456789abcdef01234567", text: $tokenInput)
                    } else {
                        SecureField(lang.text("Nhập mã kết nối 24 ký tự...", en: "Enter 24-character pairing key..."), text: $tokenInput)
                    }
                }
                .font(.system(.subheadline, design: .monospaced))
                .foregroundColor(theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(12)
                .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
            }

            if !viewModel.profile.peripheralUUID.isEmpty {
                HStack {
                    Text(lang.text("Mã định danh Bluetooth", en: "Bluetooth Device ID"))
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                    Spacer()
                    Text(viewModel.profile.peripheralUUID.prefix(18) + "...")
                        .font(.caption2.monospaced())
                        .foregroundColor(theme.textPrimary.opacity(0.82))
                }
            }

            // Live Connection Status Strip
            switch viewModel.phase {
            case .connecting(let statusText):
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(theme.accent)
                    Text(statusText)
                        .font(.caption.weight(.medium))
                        .foregroundColor(theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(theme.accent.opacity(theme.isDark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            case .connected:
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(theme.greenStatus)
                    Text(lang.text(
                        "Đã kết nối thành công với \(viewModel.displayChargerName)",
                        en: "Connected to \(viewModel.displayChargerName)"
                    ))
                        .font(.caption.weight(.medium))
                        .foregroundColor(theme.greenStatus)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(theme.greenStatus.opacity(theme.isDark ? 0.14 : 0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            case .error(let errMsg):
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(theme.redStatus)
                    Text(errMsg)
                        .font(.caption)
                        .foregroundColor(theme.redStatus)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(theme.redStatus.opacity(theme.isDark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            case .disconnected:
                EmptyView()
            }

            // Left button always stays "Lưu cấu hình"; Right button switches Connect / Cancel / Disconnect
            AdaptiveGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        viewModel.saveCredentials(name: nameInput, mac: macInput, token: tokenInput)
                    } label: {
                        Label(lang.text("Lưu cấu hình", en: "Save"), systemImage: "checkmark.shield.fill")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 20)
                    }
                    .adaptiveGlassButton(tint: theme.accent, prominent: false)

                    if viewModel.phase.isConnected {
                        Button {
                            viewModel.disconnect()
                        } label: {
                            Label(lang.text("Ngắt kết nối", en: "Disconnect"), systemImage: "bolt.slash.fill")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 20)
                        }
                        .adaptiveGlassButton(tint: .red, prominent: true)
                    } else if viewModel.phase.isBusy {
                        Button {
                            viewModel.cancelConnection()
                        } label: {
                            Label(lang.text("Huỷ kết nối", en: "Cancel"), systemImage: "xmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 20)
                        }
                        .adaptiveGlassButton(tint: .red, prominent: false)
                    } else {
                        Button {
                            viewModel.saveCredentials(name: nameInput, mac: macInput, token: tokenInput, silent: true)
                            viewModel.connectRealDevice()
                        } label: {
                            Label(lang.text("Kết nối ngay", en: "Connect Now"), systemImage: "bolt.horizontal.fill")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 20)
                        }
                        .adaptiveGlassButton(tint: .green, prominent: true)
                        .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 24)
                    }
                }
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: .blue, tintOpacity: 0.08)
    }

    private func signalIcon(for rssi: Int) -> String {
        if rssi >= -60 { return "wifi" }
        if rssi >= -78 { return "wifi" }
        return "wifi.exclamationmark"
    }
}
