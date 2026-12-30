import CoreImage
import CoreImage.CIFilterBuiltins
import SafariServices
import SwiftUI
import UIKit

private struct SafariPresentationItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct InAppSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        config.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct XiaomiQRLoginSheet: View {
    let onImport: (CloudDeviceInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var loginMethod: LoginMethod = .qrInApp
    @State private var selectedRegion: XiaomiRegion = .cn
    @State private var onlyCuktech: Bool = true

    // QR flow state
    @State private var phase: AuthPhase = .idle
    @State private var qrSession: XiaomiQRSession?
    @State private var qrImage: UIImage?
    @State private var safariItem: SafariPresentationItem?

    // Password flow state
    @State private var usernameInput: String = ""
    @State private var passwordInput: String = ""

    // Results & feedback
    @State private var devices: [CloudDeviceInfo] = []
    @State private var statusMessage: String = ""
    @State private var activeTask: Task<Void, Never>?

    private enum LoginMethod: Int, CaseIterable {
        case qrInApp = 0
        case password = 1

        var title: String {
            switch self {
            case .qrInApp: return "QR / Trong App"
            case .password: return "Tài khoản & MK"
            }
        }
    }

    private enum AuthPhase {
        case idle
        case loadingQR
        case waitingScan
        case loggingInPassword
        case fetchingDevices
        case loadedDevices
        case failed(String)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Region + Filter
                    VStack(alignment: .leading, spacing: 8) {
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
                    }

                    // Login Method Switcher
                    Picker("Phương thức đăng nhập", selection: $loginMethod) {
                        ForEach(LoginMethod.allCases, id: \.self) { method in
                            Text(method.title).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: loginMethod) { _ in
                        activeTask?.cancel()
                        safariItem = nil
                        phase = .idle
                        statusMessage = ""
                    }

                    if loginMethod == .qrInApp {
                        qrContent
                    } else {
                        passwordContent
                    }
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
            .sheet(item: $safariItem) { item in
                InAppSafariView(url: item.url)
                    .ignoresSafeArea()
            }
        }
    }

    // MARK: - QR / In-App Browser Mode

    @ViewBuilder
    private var qrContent: some View {
        switch phase {
        case .idle:
            VStack(spacing: 14) {
                Image(systemName: "qrcode")
                    .font(.system(size: 50))
                    .foregroundColor(.cyan)
                Text("Đăng nhập QR ngay trong ứng dụng")
                    .font(.headline)
                Text("Bấm 'Tạo mã QR' rồi bấm 'Mở xác nhận ngay trong app' (giữ kết nối sống liên tục để không bị báo QR hết hạn), hoặc dùng máy khác mở Mi Home quét mã.")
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
            loadingCard("Đang tạo phiên đăng nhập QR mới với account.xiaomi.com...")

        case .waitingScan:
            VStack(spacing: 14) {
                if let img = qrImage {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 210, height: 210)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                }

                HStack(spacing: 8) {
                    ProgressView()
                    Text("Kết nối xác thực đang hoạt động...")
                        .font(.subheadline.weight(.medium))
                }

                Text("Nhấn nút xanh bên dưới để mở trang xác nhận Xiaomi NGAY BÊN TRONG APP (không thoát ra Safari ngoài nên mã QR sẽ không bị hết hạn). Sau khi bấm '确认登录', cửa sổ sẽ tự động đóng.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                if let session = qrSession, let url = URL(string: session.loginURL) {
                    Button {
                        safariItem = SafariPresentationItem(url: url)
                    } label: {
                        Label("Mở xác nhận ngay trong app", systemImage: "safari.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)

                    HStack(spacing: 10) {
                        Button {
                            startQRLoginFlow()
                        } label: {
                            Label("Làm mới QR", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                        .tint(.orange)

                        Button {
                            UIPasteboard.general.string = session.loginURL
                            statusMessage = "Đã sao chép link đăng nhập"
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

        case .fetchingDevices, .loggingInPassword:
            loadingCard("Đăng nhập thành công! Đang lấy danh sách củ sạc từ máy chủ \(selectedRegion.rawValue.uppercased())...")

        case .loadedDevices:
            deviceResultsView

        case .failed(let msg):
            errorCard(msg) {
                startQRLoginFlow()
            }
        }
    }

    // MARK: - Direct Username / Password Mode

    @ViewBuilder
    private var passwordContent: some View {
        switch phase {
        case .idle, .loadingQR, .waitingScan:
            VStack(alignment: .leading, spacing: 14) {
                Text("Đăng nhập trực tiếp Tài khoản Xiaomi")
                    .font(.headline)
                Text("Mật khẩu chỉ gửi trực tiếp tới máy chủ account.xiaomi.com (dạng mã băm MD5) để lấy BLE Token một lần duy nhất và không bao giờ lưu lại trên máy.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Email / Số điện thoại (+84...) / Mi ID")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    TextField("Nhập tài khoản Xiaomi...", text: $usernameInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Mật khẩu")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    SecureField("Nhập mật khẩu...", text: $passwordInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    startPasswordLoginFlow()
                } label: {
                    Label("Đăng nhập & Lấy BLE Token", systemImage: "key.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .disabled(usernameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || passwordInput.isEmpty)
            }
            .padding(16)
            .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 18))

        case .loggingInPassword:
            loadingCard("Đang xác thực tài khoản với account.xiaomi.com...")

        case .fetchingDevices:
            loadingCard("Đăng nhập thành công! Đang lấy danh sách củ sạc từ máy chủ \(selectedRegion.rawValue.uppercased())...")

        case .loadedDevices:
            deviceResultsView

        case .failed(let msg):
            errorCard(msg) {
                phase = .idle
            }
        }
    }

    // MARK: - Shared Result / Loading / Error Cards

    private var deviceResultsView: some View {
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
                    Text("Kiểm tra lại bạn đã chọn đúng vùng Trung Quốc (CN) và đã thêm củ sạc trong app Mi Home chưa, hoặc tắt bộ lọc 'Chỉ lọc thiết bị Cuktech'.")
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
    }

    private func loadingCard(_ text: String) -> some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.2)
            Text(text)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(30)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16))
    }

    private func errorCard(_ msg: String, onRetry: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundColor(.red)
            Text(msg)
                .font(.caption)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            Button("Thử lại", action: onRetry)
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Actions

    private func startQRLoginFlow() {
        activeTask?.cancel()
        safariItem = nil
        statusMessage = ""
        phase = .loadingQR
        let region = selectedRegion
        let filterCuktech = onlyCuktech

        activeTask = Task {
            let client = XiaomiCloudClient(region: region)
            do {
                let session = try await client.requestQRSession()
                let renderedImage: UIImage? = session.qrImageData.flatMap { UIImage(data: $0) }
                    ?? generateQRCode(from: session.loginURL)

                await MainActor.run {
                    self.qrSession = session
                    self.qrImage = renderedImage
                    self.phase = .waitingScan
                }

                try await client.waitForQRConfirmation(
                    longPollURL: session.longPollURL,
                    timeout: session.timeoutSeconds
                )

                await MainActor.run {
                    // Auto-dismiss in-app Safari confirmation sheet as soon as login succeeds
                    self.safariItem = nil
                    self.phase = .fetchingDevices
                }

                let found = try await client.listDevices(onlyCuktech: filterCuktech)
                await MainActor.run {
                    self.devices = found
                    self.phase = .loadedDevices
                }
            } catch is CancellationError {
                // Cancelled by user
            } catch {
                await MainActor.run {
                    self.safariItem = nil
                    self.phase = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func startPasswordLoginFlow() {
        activeTask?.cancel()
        statusMessage = ""
        phase = .loggingInPassword
        let region = selectedRegion
        let filterCuktech = onlyCuktech
        let user = usernameInput
        let pass = passwordInput

        activeTask = Task {
            let client = XiaomiCloudClient(region: region)
            do {
                try await client.loginWithPassword(username: user, password: pass)
                await MainActor.run {
                    self.passwordInput = ""
                    self.phase = .fetchingDevices
                }
                let found = try await client.listDevices(onlyCuktech: filterCuktech)
                await MainActor.run {
                    self.devices = found
                    self.phase = .loadedDevices
                }
            } catch is CancellationError {
                // Cancelled by user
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
