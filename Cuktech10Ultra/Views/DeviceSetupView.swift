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
    @State private var showClearConfirm: Bool = false

    private var lang: AppLanguage { viewModel.appLanguage }
    private var theme: LiquidTheme { LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle) }

    var body: some View {
        ZStack {
            LiquidAmbientCanvas()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    LiquidPageTitle(title: lang.text("Kết nối thiết bị", en: "Device Setup"))

                    // Step 1: Xiaomi Cloud CN Token Fetcher
                    LiquidSectionHeader(
                        title: lang.text("Bước 1 • Lấy khóa xác thực (1 lần duy nhất)", en: "Step 1 • Fetch Auth Token (One-Time)"),
                        icon: "icloud.and.arrow.down.fill"
                    )
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            showQRLoginSheet = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.title2)
                                    .foregroundColor(theme.accent)
                                    .frame(width: 44, height: 44)
                                    .background(theme.accent.opacity(theme.isDark ? 0.18 : 0.12), in: Circle())
                                    .overlay(Circle().strokeBorder(theme.accent.opacity(0.45), lineWidth: 0.9))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lang.text("Lấy BLE Token qua Xiaomi Cloud (CN)", en: "Fetch BLE Token via Xiaomi Cloud (CN)"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(theme.textPrimary)
                                    Text(lang.text(
                                        "Hỗ trợ xác nhận QR ngay trong app hoặc Tài khoản & Mật khẩu Mi Home nội địa",
                                        en: "Supports in-app QR confirmation or Xiaomi Account & Password login"
                                    ))
                                        .font(.caption2)
                                        .foregroundColor(theme.textSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.textMuted)
                            }
                        }
                        .buttonStyle(.plain)

                        Text(lang.text(
                            "Ứng dụng không lưu mật khẩu hay cookie Xiaomi. Sau khi có 12-byte BLE Token (24 ký tự hex), mọi thao tác đều chạy 100% offline qua Bluetooth.",
                            en: "The app never stores your Xiaomi password or cookies. Once the 12-byte BLE Token (24 hex chars) is saved, everything runs 100% offline over Bluetooth."
                        ))
                            .font(.caption2)
                            .foregroundColor(theme.textMuted)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.10, highlighted: !viewModel.hasConfiguredToken)

                    // Step 2: Saved Credentials & Auto-Connect Option
                    LiquidSectionHeader(
                        title: lang.text("Bước 2 • Thông tin củ sạc (Keychain)", en: "Step 2 • Charger Credentials (Keychain)"),
                        icon: "key.fill"
                    )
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
                                "Địa chỉ MAC Bluetooth (không bắt buộc nếu chọn từ danh sách quét)",
                                en: "Bluetooth MAC Address (optional if selected from BLE scan)"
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
                                Text(lang.text("BLE Token (24 ký tự hex)", en: "BLE Token (24 hex chars)"))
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
                                    SecureField(lang.text("Nhập 24 ký tự hex Token...", en: "Enter 24-character hex token..."), text: $tokenInput)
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
                                Text("CoreBluetooth UUID")
                                    .font(.caption)
                                    .foregroundColor(theme.textSecondary)
                                Spacer()
                                Text(viewModel.profile.peripheralUUID.prefix(18) + "...")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(theme.textPrimary.opacity(0.82))
                            }
                        }

                        Divider().overlay(theme.divider)

                        // Opt-in Auto-Connect on Launch Toggle
                        Toggle(isOn: $viewModel.autoConnectOnLaunch) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lang.text("Tự động kết nối khi mở app", en: "Auto-Connect on Launch"))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(theme.textPrimary)
                                Text(lang.text(
                                    "Tự động kết nối lại củ sạc nếu khả dụng khi mở ứng dụng",
                                    en: "Automatically connect to the charger if nearby when opening the app"
                                ))
                                    .font(.caption2)
                                    .foregroundColor(theme.textSecondary)
                            }
                        }
                        .tint(theme.accent)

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
                                    "Đã kết nối BLE thành công với \(viewModel.displayChargerName)",
                                    en: "Connected via BLE to \(viewModel.displayChargerName)"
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

                        // Left button always stays "Lưu cấu hình"; Right button toggles Connect / Cancel / Disconnect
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

                    // Step 3: BLE Scanner
                    LiquidSectionHeader(
                        title: lang.text("Bước 3 • Quét thiết bị BLE 0xFE95", en: "Step 3 • Scan BLE 0xFE95 Devices"),
                        icon: "antenna.radiowaves.left.and.right"
                    )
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
                                     : lang.text("Quét củ sạc 0xFE95 xung quanh", en: "Scan Nearby 0xFE95 Chargers"))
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
                                                            Text("AD1204U")
                                                                .font(.system(size: 10, weight: .bold))
                                                                .lineLimit(1)
                                                                .fixedSize(horizontal: true, vertical: false)
                                                                .padding(.horizontal, 6)
                                                                .padding(.vertical, 2)
                                                                .background(theme.accent.opacity(theme.isDark ? 0.24 : 0.14), in: Capsule())
                                                                .foregroundColor(theme.accent)
                                                        }
                                                        if item.isOSConnected {
                                                            Text(lang.text("OS đã nối", en: "OS Connected"))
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
                                                            Text("MAC: \(mac)")
                                                        }
                                                        if let pdid = item.pdid {
                                                            Text(String(format: "PDID: 0x%04X", pdid))
                                                        }
                                                        if !item.isOSConnected {
                                                            Text("\(item.rssi) dBm")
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
                            "Lưu ý: Cuktech 10 Ultra chỉ cho phép 1 kết nối BLE tại một thời điểm. Nếu không quét thấy, hãy đóng hoàn toàn app Mi Home hoặc rút củ sạc 3 giây rồi cắm lại.",
                            en: "Note: Cuktech 10 Ultra allows only 1 active BLE connection at a time. If not found, force-quit Mi Home or unplug the charger for 3 seconds."
                        ))
                            .font(.caption2)
                            .foregroundColor(theme.textMuted)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.07)

                    // Clear Saved Data
                    Button {
                        showClearConfirm = true
                    } label: {
                        Label(lang.text("Xóa Token & MAC đã lưu", en: "Clear Saved Token & MAC"), systemImage: "trash")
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
        .alert(lang.text("Xóa thông tin đã lưu?", en: "Clear Saved Credentials?"), isPresented: $showClearConfirm) {
            Button(lang.text("Hủy", en: "Cancel"), role: .cancel) {}
            Button(lang.text("Xóa", en: "Clear"), role: .destructive) {
                viewModel.clearSavedCredentials()
                nameInput = viewModel.displayChargerName
                macInput = ""
                tokenInput = ""
            }
        }
    }
}
