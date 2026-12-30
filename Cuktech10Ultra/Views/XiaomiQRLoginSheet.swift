import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct XiaomiQRLoginSheet: View {
    let onImport: (CloudDeviceInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRegion: XiaomiRegion = .cn
    @State private var onlyCuktech: Bool = true
    @State private var phase: QRPhase = .idle
    @State private var qrSession: XiaomiQRSession?
    @State private var qrImage: UIImage?
    @State private var devices: [CloudDeviceInfo] = []
    @State private var statusMessage: String = ""
    @State private var activeTask: Task<Void, Never>?

    private enum QRPhase {
        case idle
        case loadingQR
        case waitingScan
        case fetchingDevices
        case loadedDevices
        case failed(String)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Region Picker (Default Mainland China CN for domestic Cuktech 10 Ultra)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MÁY CHỦ MI HOME")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                        Picker("Vùng máy chủ", selection: $selectedRegion) {
                            ForEach(XiaomiRegion.allCases) { region in
                                Text(region.displayName).tag(region)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 12))

                        Toggle("Chỉ lọc thiết bị Cuktech (njcuk.fitting.ad1204)", isOn: $onlyCuktech)
                            .font(.caption)
                            .padding(.top, 4)
                    }

                    contentForPhase
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Đăng nhập Xiaomi Cloud")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        activeTask?.cancel()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                activeTask?.cancel()
            }
        }
    }

    @ViewBuilder
    private var contentForPhase: some View {
        switch phase {
        case .idle:
            VStack(spacing: 14) {
                Image(systemName: "qrcode")
                    .font(.system(size: 54))
                    .foregroundColor(.cyan)
                Text("Lấy BLE Token tự động từ Mi Home")
                    .font(.headline)
                Text("Bản Cuktech 10 Ultra nội địa cần được thêm vào app Mi Home (vùng Trung Quốc đại lục - CN) trước ít nhất 1 lần. Sau khi quét QR xác nhận, app sẽ lấy MAC & 12-byte BLE Token rồi chạy hoàn toàn offline.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    startQRLoginFlow()
                } label: {
                    Label("Tạo mã QR đăng nhập", systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
            .padding(18)
            .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 18))

        case .loadingQR:
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text("Đang tạo phiên đăng nhập QR với account.xiaomi.com...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(30)

        case .waitingScan:
            VStack(spacing: 14) {
                if let img = qrImage {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(14)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                }

                HStack(spacing: 8) {
                    ProgressView()
                    Text("Đang chờ bạn xác nhận đăng nhập...")
                        .font(.subheadline.weight(.medium))
                }

                Text("Dùng app Mi Home trên máy khác để quét mã trên, HOẶC nhấn nút bên dưới để mở trực tiếp / sao chép link xác nhận trên chính iPhone này.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                if let session = qrSession {
                    HStack(spacing: 10) {
                        if let url = URL(string: session.loginURL) {
                            Link(destination: url) {
                                Label("Mở xác nhận", systemImage: "safari")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.cyan)
                        }

                        Button {
                            UIPasteboard.general.string = session.loginURL
                            statusMessage = "Đã sao chép link đăng nhập vào bộ nhớ tạm"
                        } label: {
                            Label("Chép link", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage)
                        .font(.caption2)
                        .foregroundColor(.green)
                }
            }
            .padding(16)
            .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 18))

        case .fetchingDevices:
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text("Đăng nhập thành công! Đang lấy danh sách củ sạc từ máy chủ \(selectedRegion.rawValue.uppercased())...")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(30)

        case .loadedDevices:
            VStack(alignment: .leading, spacing: 12) {
                Text("Chọn củ sạc để nhập BLE Token:")
                    .font(.subheadline.weight(.semibold))

                if devices.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.title2)
                            .foregroundColor(.orange)
                        Text("Không tìm thấy Cuktech 10 Ultra trên vùng \(selectedRegion.rawValue.uppercased()).")
                            .font(.subheadline.weight(.medium))
                        Text("Kiểm tra lại bạn đã chọn đúng vùng Trung Quốc (CN) và đã thêm củ sạc trong app Mi Home chưa, hoặc tắt bộ lọc 'Chỉ lọc Cuktech'.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Thử lại") {
                            phase = .idle
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16))
                } else {
                    ForEach(devices) { dev in
                        Button {
                            onImport(dev)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: dev.isCuktech10Ultra ? "bolt.batteryblock.fill" : "cpu")
                                    .font(.title2)
                                    .foregroundColor(.cyan)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dev.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                    Text("\(dev.model) • MAC: \(dev.mac)")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                    Text("Token: \(dev.bestBLEToken.prefix(8))•••••••• (\(dev.bestBLEToken.count) hex)")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.green)
                                }
                                Spacer()
                                Text("Chọn")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.cyan, in: Capsule())
                                    .foregroundColor(.black)
                            }
                            .padding(12)
                            .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case .failed(let msg):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundColor(.red)
                Text(msg)
                    .font(.caption)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Button("Thử lại") {
                    startQRLoginFlow()
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func startQRLoginFlow() {
        activeTask?.cancel()
        statusMessage = ""
        phase = .loadingQR
        let region = selectedRegion
        let filterCuktech = onlyCuktech

        activeTask = Task {
            let client = XiaomiCloudClient(region: region)
            do {
                let session = try await client.requestQRSession()
                await MainActor.run {
                    self.qrSession = session
                    self.qrImage = generateQRCode(from: session.loginURL)
                    self.phase = .waitingScan
                }

                try await client.waitForQRConfirmation(
                    longPollURL: session.longPollURL,
                    timeout: session.timeoutSeconds
                )

                await MainActor.run {
                    self.phase = .fetchingDevices
                }

                let found = try await client.listDevices(onlyCuktech: filterCuktech)
                await MainActor.run {
                    self.devices = found
                    self.phase = .loadedDevices
                }
            } catch is CancellationError {
                // Dismissed by user
            } catch {
                await MainActor.run {
                    self.phase = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
