import SwiftUI

struct DeviceSetupView: View {
    @ObservedObject var viewModel: ChargerViewModel

    @State private var macInput: String = ""
    @State private var tokenInput: String = ""
    @State private var showTokenText: Bool = false
    @State private var showQRLoginSheet: Bool = false
    @State private var showClearConfirm: Bool = false

    var body: some View {
        NavigationStack {
            List {
                // 1. Xiaomi Cloud CN One-Time Token Fetcher
                Section {
                    Button {
                        showQRLoginSheet = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.title2)
                                .foregroundColor(.cyan)
                                .frame(width: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Lấy BLE Token qua Xiaomi Cloud (CN)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                Text("Quét QR bằng app Mi Home nội địa 1 lần duy nhất để tự động điền MAC & Token")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Bước 1 • Lấy khóa xác thực (1 lần duy nhất)")
                } footer: {
                    Text("Ứng dụng không lưu mật khẩu hay cookie Xiaomi. Sau khi lấy được 12-byte BLE Token (24 ký tự hex), kết nối chạy 100% offline qua Bluetooth.")
                }

                // 2. Manual Credentials / Keychain
                Section("Bước 2 • Thông tin củ sạc (Lưu trong Keychain)") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Địa chỉ MAC Bluetooth (không bắt buộc nếu chọn từ danh sách quét)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        TextField("AA:BB:CC:DD:EE:FF", text: $macInput)
                            .font(.system(.subheadline, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("StandardAuth BLE Token (24 ký tự hex)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Spacer()
                            Button(showTokenText ? "Ẩn" : "Hiện") {
                                showTokenText.toggle()
                            }
                            .font(.caption2)
                        }
                        if showTokenText {
                            TextField("0123456789abcdef01234567", text: $tokenInput)
                                .font(.system(.subheadline, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Nhập 24 ký tự hex Token...", text: $tokenInput)
                                .font(.system(.subheadline, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }

                    if !viewModel.profile.peripheralUUID.isEmpty {
                        LabeledContent("CoreBluetooth UUID") {
                            Text(viewModel.profile.peripheralUUID.prefix(18) + "...")
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            viewModel.saveCredentials(mac: macInput, token: tokenInput)
                        } label: {
                            Label("Lưu cấu hình", systemImage: "checkmark.shield.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)

                        Button {
                            viewModel.saveCredentials(mac: macInput, token: tokenInput)
                            viewModel.connectRealDevice()
                        } label: {
                            Label("Kết nối ngay", systemImage: "bolt.horizontal.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.green)
                        .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 24)
                    }
                    .padding(.vertical, 4)
                }

                // 3. BLE Scanner (0xFE95 + PDID 0x660E)
                Section {
                    Button {
                        if viewModel.isScanning {
                            viewModel.stopScan()
                        } else {
                            viewModel.startScan()
                        }
                    } label: {
                        HStack {
                            Image(systemName: viewModel.isScanning ? "stop.circle.fill" : "antenna.radiowaves.left.and.right")
                                .foregroundColor(viewModel.isScanning ? .red : .cyan)
                            Text(viewModel.isScanning ? "Dừng quét Bluetooth" : "Quét củ sạc 0xFE95 xung quanh")
                                .fontWeight(.semibold)
                            Spacer()
                            if viewModel.isScanning {
                                ProgressView()
                            }
                        }
                    }

                    if let scanErr = viewModel.scanError {
                        Text(scanErr)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    ForEach(viewModel.discoveredChargers) { item in
                        Button {
                            viewModel.selectDiscoveredCharger(item)
                            macInput = viewModel.profile.mac
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.likelyCuktech10Ultra ? "bolt.batteryblock.fill" : "wave.3.right")
                                    .foregroundColor(item.likelyCuktech10Ultra ? .cyan : .secondary)
                                    .font(.title3)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white)
                                        if item.likelyCuktech10Ultra {
                                            Text("AD1204U")
                                                .font(.caption2.weight(.bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.cyan.opacity(0.2), in: Capsule())
                                                .foregroundColor(.cyan)
                                        }
                                        if item.isOSConnected {
                                            Text("OS đã nối")
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.green.opacity(0.2), in: Capsule())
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
                                    .foregroundColor(.secondary)
                                }

                                Spacer()

                                if viewModel.profile.peripheralUUID == item.id.uuidString {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Bước 3 • Quét thiết bị BLE")
                } footer: {
                    Text("Lưu ý: Cuktech 10 Ultra chỉ cho phép 1 kết nối BLE tại một thời điểm. Nếu không quét thấy, hãy đóng hoàn toàn app Mi Home hoặc rút củ sạc 3 giây rồi cắm lại.")
                }

                // 4. Demo & Danger Zone
                Section("Tiện ích & Kiểm thử") {
                    Button {
                        viewModel.connectDemoMock()
                    } label: {
                        Label("Chạy chế độ Mô phỏng AD1204U (Không cần củ sạc)", systemImage: "cpu")
                            .foregroundColor(.orange)
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Xóa Token & MAC đã lưu", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Kết nối thiết bị")
            .onAppear {
                macInput = viewModel.profile.mac
                tokenInput = viewModel.bleTokenHex
            }
            .onDisappear {
                viewModel.stopScan()
            }
            .sheet(isPresented: $showQRLoginSheet) {
                XiaomiQRLoginSheet { importedDevice in
                    viewModel.importFromCloudDevice(importedDevice)
                    macInput = viewModel.profile.mac
                    tokenInput = viewModel.bleTokenHex
                    showQRLoginSheet = false
                }
            }
            .alert("Xóa thông tin đã lưu?", isPresented: $showClearConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Xóa", role: .destructive) {
                    viewModel.clearSavedCredentials()
                    macInput = ""
                    tokenInput = ""
                }
            }
        }
    }
}
