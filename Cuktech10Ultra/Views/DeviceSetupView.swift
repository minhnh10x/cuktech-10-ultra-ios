import SwiftUI

struct DeviceSetupView: View {
    @ObservedObject var viewModel: ChargerViewModel

    @State private var nameInput: String = ""
    @State private var macInput: String = ""
    @State private var tokenInput: String = ""
    @State private var showTokenText: Bool = false
    @State private var showQRLoginSheet: Bool = false
    @State private var showClearConfirm: Bool = false

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidAmbientCanvas(intensity: 0.42)

                ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Step 1: Xiaomi Cloud CN Token Fetcher
                    LiquidSectionHeader(title: "Bước 1 • Lấy khóa xác thực (1 lần duy nhất)", icon: "icloud.and.arrow.down.fill")
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            showQRLoginSheet = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.title2)
                                    .foregroundColor(.cyan)
                                    .frame(width: 44, height: 44)
                                    .background(Color.cyan.opacity(0.18), in: Circle())
                                    .overlay(Circle().strokeBorder(Color.cyan.opacity(0.45), lineWidth: 0.9))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Lấy BLE Token qua Xiaomi Cloud (CN)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text("Hỗ trợ xác nhận QR ngay trong app hoặc Tài khoản & Mật khẩu Mi Home nội địa")
                                        .font(.caption2)
                                        .foregroundColor(.white.opacity(0.66))
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(.white.opacity(0.55))
                            }
                        }
                        .buttonStyle(.plain)

                        Text("Ứng dụng không lưu mật khẩu hay cookie Xiaomi. Sau khi có 12-byte BLE Token (24 ký tự hex), mọi thao tác đều chạy 100% offline qua Bluetooth.")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.10, highlighted: !viewModel.hasConfiguredToken)

                    // Step 2: Saved Credentials
                    LiquidSectionHeader(title: "Bước 2 • Thông tin củ sạc (Keychain)", icon: "key.fill")
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Tên hiển thị củ sạc")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.62))
                            TextField("CUKTECH 10 Ultra", text: $nameInput)
                                .font(.subheadline)
                                .padding(12)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Địa chỉ MAC Bluetooth (không bắt buộc nếu chọn từ danh sách quét)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.62))
                            TextField("AA:BB:CC:DD:EE:FF", text: $macInput)
                                .font(.system(.subheadline, design: .monospaced))
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("StandardAuth BLE Token (24 ký tự hex)")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.62))
                                Spacer()
                                Button(showTokenText ? "Ẩn" : "Hiện") {
                                    showTokenText.toggle()
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.cyan)
                            }
                            Group {
                                if showTokenText {
                                    TextField("0123456789abcdef01234567", text: $tokenInput)
                                } else {
                                    SecureField("Nhập 24 ký tự hex Token...", text: $tokenInput)
                                }
                            }
                            .font(.system(.subheadline, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(12)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                        }

                        if !viewModel.profile.peripheralUUID.isEmpty {
                            HStack {
                                Text("CoreBluetooth UUID")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.60))
                                Spacer()
                                Text(viewModel.profile.peripheralUUID.prefix(18) + "...")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.white.opacity(0.78))
                            }
                        }

                        // Live Connection Status Strip
                        switch viewModel.phase {
                        case .connecting(let statusText):
                            HStack(spacing: 8) {
                                ProgressView()
                                    .tint(.cyan)
                                    .scaleEffect(0.85)
                                Text(statusText)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.cyan)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        case .connected:
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("Đã kết nối BLE thành công với \(viewModel.displayChargerName)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.green)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        case .error(let errMsg):
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.red)
                                Text(errMsg)
                                    .font(.caption)
                                    .foregroundColor(.red.opacity(0.95))
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        case .disconnected:
                            EmptyView()
                        }

                        AdaptiveGlassContainer(spacing: 10) {
                            HStack(spacing: 10) {
                                Button {
                                    viewModel.saveCredentials(name: nameInput, mac: macInput, token: tokenInput)
                                } label: {
                                    Label("Lưu cấu hình", systemImage: "checkmark.shield.fill")
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                }
                                .adaptiveGlassButton(tint: .cyan, prominent: false)

                                if viewModel.phase.isConnected {
                                    Button {
                                        viewModel.disconnect()
                                    } label: {
                                        Label("Ngắt kết nối", systemImage: "bolt.slash.fill")
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity)
                                    }
                                    .adaptiveGlassButton(tint: .red, prominent: true)
                                } else if viewModel.phase.isBusy {
                                    Button {} label: {
                                        HStack(spacing: 6) {
                                            ProgressView()
                                                .tint(.white)
                                                .scaleEffect(0.8)
                                            Text("Đang kết nối...")
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .adaptiveGlassButton(tint: .cyan, prominent: false)
                                    .disabled(true)
                                } else {
                                    Button {
                                        viewModel.saveCredentials(name: nameInput, mac: macInput, token: tokenInput, silent: true)
                                        viewModel.connectRealDevice()
                                    } label: {
                                        Label("Kết nối ngay", systemImage: "bolt.horizontal.fill")
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .frame(maxWidth: .infinity)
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
                    LiquidSectionHeader(title: "Bước 3 • Quét thiết bị BLE 0xFE95", icon: "antenna.radiowaves.left.and.right")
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
                                        .tint(.white)
                                        .scaleEffect(0.85)
                                } else {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                }
                                Text(viewModel.isScanning ? "Dừng quét Bluetooth" : "Quét củ sạc 0xFE95 xung quanh")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: viewModel.isScanning ? .red : .cyan, prominent: true)

                        if let scanErr = viewModel.scanError {
                            Text(scanErr)
                                .font(.caption)
                                .foregroundColor(.red)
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
                                                    .foregroundColor(item.likelyCuktech10Ultra ? .cyan : .white.opacity(0.60))
                                                    .font(.title3)
                                                    .frame(width: 34, height: 34)
                                                    .background(
                                                        (item.likelyCuktech10Ultra ? Color.cyan : Color.white).opacity(0.14),
                                                        in: Circle()
                                                    )

                                                VStack(alignment: .leading, spacing: 3) {
                                                    HStack(spacing: 6) {
                                                        Text(item.name)
                                                            .font(.subheadline.weight(.semibold))
                                                            .foregroundColor(.white)
                                                            .lineLimit(1)
                                                        if item.likelyCuktech10Ultra {
                                                            Text("AD1204U")
                                                                .font(.system(size: 10, weight: .bold))
                                                                .lineLimit(1)
                                                                .fixedSize(horizontal: true, vertical: false)
                                                                .padding(.horizontal, 6)
                                                                .padding(.vertical, 2)
                                                                .background(Color.cyan.opacity(0.24), in: Capsule())
                                                                .foregroundColor(.cyan)
                                                        }
                                                        if item.isOSConnected {
                                                            Text("OS đã nối")
                                                                .font(.system(size: 10, weight: .semibold))
                                                                .lineLimit(1)
                                                                .fixedSize(horizontal: true, vertical: false)
                                                                .padding(.horizontal, 6)
                                                                .padding(.vertical, 2)
                                                                .background(Color.green.opacity(0.24), in: Capsule())
                                                                .foregroundColor(.green)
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
                                                    .foregroundColor(.white.opacity(0.62))
                                                }

                                                Spacer()

                                                if isSelected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundColor(.green)
                                                        .font(.title3)
                                                }
                                            }
                                            .padding(12)
                                            .liquidGlass(
                                                cornerRadius: 16,
                                                tint: isSelected ? .green : .cyan,
                                                tintOpacity: isSelected ? 0.16 : 0.06,
                                                highlighted: isSelected,
                                                interactive: true
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        Text("Lưu ý: Cuktech 10 Ultra chỉ cho phép 1 kết nối BLE tại một thời điểm. Nếu không quét thấy, hãy đóng hoàn toàn app Mi Home hoặc rút củ sạc 3 giây rồi cắm lại.")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.58))
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24, tint: .cyan, tintOpacity: 0.07)

                    // Clear Saved Data
                    Button {
                        showClearConfirm = true
                    } label: {
                        Label("Xóa Token & MAC đã lưu", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .adaptiveGlassButton(tint: .red, prominent: false)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            }
            .navigationTitle("Kết nối thiết bị")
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
                XiaomiQRLoginSheet { importedDevice in
                    viewModel.importFromCloudDevice(importedDevice)
                    nameInput = viewModel.displayChargerName
                    macInput = viewModel.profile.mac
                    tokenInput = viewModel.bleTokenHex
                    showQRLoginSheet = false
                }
            }
            .alert("Xóa thông tin đã lưu?", isPresented: $showClearConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Xóa", role: .destructive) {
                    viewModel.clearSavedCredentials()
                    nameInput = viewModel.displayChargerName
                    macInput = ""
                    tokenInput = ""
                }
            }
        }
        .background(Color.clear)
    }
}
