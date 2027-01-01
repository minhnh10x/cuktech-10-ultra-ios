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
    let language: AppLanguage
    let onImport: (CloudDeviceInfo) -> Void

    init(language: AppLanguage = .vietnamese, onImport: @escaping (CloudDeviceInfo) -> Void) {
        self.language = language
        self.onImport = onImport
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle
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

    private var lang: AppLanguage { language }
    private var theme: LiquidTheme { LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle) }

    private enum LoginMethod: Int, CaseIterable {
        case qrInApp = 0
        case password = 1

        func title(in language: AppLanguage) -> String {
            switch self {
            case .qrInApp: return language.text("QR / Trong App", en: "QR / In-App")
            case .password: return language.text("Tài khoản & MK", en: "Account & Password")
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
            ZStack {
                theme.sheetBackdrop
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // Region + Filter Glass Panel
                        VStack(alignment: .leading, spacing: 10) {
                            Text(lang.text("MÁY CHỦ MI HOME", en: "MI HOME SERVER"))
                                .font(.caption2.weight(.bold))
                                .tracking(1.0)
                                .foregroundColor(theme.textSecondary)

                            Picker(lang.text("Vùng máy chủ", en: "Server Region"), selection: $selectedRegion) {
                                ForEach(XiaomiRegion.allCases) { region in
                                    Text(region.displayName).tag(region)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(theme.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))

                            Toggle(lang.text(
                                "Chỉ hiển thị củ sạc Cuktech 10 Ultra",
                                en: "Only show Cuktech 10 Ultra chargers"
                            ), isOn: $onlyCuktech)
                                .font(.caption)
                                .foregroundColor(theme.textPrimary)
                                .tint(theme.accent)
                        }
                        .padding(14)
                        .liquidGlass(cornerRadius: 22, tint: theme.accent, tintOpacity: 0.07)

                        // Liquid Glass Segmented Switcher
                        HStack(spacing: 6) {
                            ForEach(LoginMethod.allCases, id: \.self) { method in
                                let active = loginMethod == method
                                Button {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                        loginMethod = method
                                    }
                                } label: {
                                    Text(method.title(in: lang))
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(active ? .white : theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            active ? theme.accent.opacity(theme.isDark ? 0.45 : 0.88) : Color.clear,
                                            in: Capsule()
                                        )
                                        .overlay(
                                            Capsule().strokeBorder(
                                                active ? theme.accent : Color.clear,
                                                lineWidth: 0.8
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(5)
                        .liquidGlassCapsule(tint: theme.accent, tintOpacity: 0.08)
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
            }
            .navigationTitle(lang.text("Đăng nhập Xiaomi Cloud", en: "Xiaomi Cloud Login"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang.text("Đóng", en: "Close")) {
                        activeTask?.cancel()
                        dismiss()
                    }
                    .foregroundColor(theme.accent)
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
                    .foregroundColor(theme.accent)
                Text(lang.text("Đăng nhập QR ngay trong ứng dụng", en: "In-App QR Login"))
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
                Text(lang.text(
                    "Bấm 'Tạo mã QR' rồi bấm 'Mở xác nhận ngay trong app' (giữ kết nối sống liên tục để không bị báo QR hết hạn), hoặc dùng máy khác mở Mi Home quét mã.",
                    en: "Tap 'Generate QR Code', then tap 'Open Confirmation In-App' (keeps the session alive so the QR won't expire), or scan with Mi Home on another device."
                ))
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)

                Button {
                    startQRLoginFlow()
                } label: {
                    Label(lang.text("Tạo mã QR đăng nhập", en: "Generate Login QR Code"), systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButton(tint: theme.accent, prominent: true)
            }
            .padding(18)
            .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.08)

        case .loadingQR:
            loadingCard(lang.text(
                "Đang tạo phiên đăng nhập QR mới với account.xiaomi.com...",
                en: "Creating a new QR login session with account.xiaomi.com..."
            ))

        case .waitingScan:
            VStack(spacing: 14) {
                if let img = qrImage {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 210, height: 210)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(theme.surfaceBorder, lineWidth: 0.8)
                        )
                }

                HStack(spacing: 8) {
                    ProgressView()
                        .tint(theme.accent)
                    Text(lang.text("Kết nối xác thực đang hoạt động...", en: "Waiting for login confirmation..."))
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.textPrimary)
                }

                Text(lang.text(
                    "Nhấn nút xanh bên dưới để mở trang xác nhận Xiaomi NGAY BÊN TRONG APP (giữ kết nối sống liên tục). Sau khi bấm '确认登录', cửa sổ sẽ tự động đóng.",
                    en: "Tap the button below to open Xiaomi confirmation IN-APP (keeps the session alive). After confirming login, this window will close automatically."
                ))
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)

                if let session = qrSession, let url = URL(string: session.loginURL) {
                    Button {
                        safariItem = SafariPresentationItem(url: url)
                    } label: {
                        Label(lang.text("Mở xác nhận ngay trong app", en: "Open Confirmation In-App"), systemImage: "safari.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .adaptiveGlassButton(tint: theme.accent, prominent: true)

                    HStack(spacing: 10) {
                        Button {
                            startQRLoginFlow()
                        } label: {
                            Label(lang.text("Làm mới QR", en: "Refresh QR"), systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: .orange, prominent: false)

                        Button {
                            UIPasteboard.general.string = session.loginURL
                            statusMessage = lang.text("Đã sao chép link đăng nhập", en: "Copied login link")
                        } label: {
                            Label(lang.text("Chép link", en: "Copy Link"), systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .adaptiveGlassButton(tint: theme.isDark ? .white : .gray, prominent: false)
                    }
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage)
                        .font(.caption2)
                        .foregroundColor(theme.greenStatus)
                }
            }
            .padding(18)
            .liquidGlass(cornerRadius: 24, tint: theme.accent, tintOpacity: 0.09, highlighted: true)

        case .fetchingDevices, .loggingInPassword:
            loadingCard(lang.text(
                "Đăng nhập thành công! Đang lấy danh sách củ sạc từ máy chủ \(selectedRegion.rawValue.uppercased())...",
                en: "Signed in! Fetching charger list from \(selectedRegion.rawValue.uppercased()) server..."
            ))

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
                Text(lang.text("Đăng nhập trực tiếp Tài khoản Xiaomi", en: "Direct Xiaomi Account Login"))
                    .font(.headline)
                    .foregroundColor(theme.textPrimary)
                Text(lang.text(
                    "Mật khẩu chỉ gửi trực tiếp tới máy chủ account.xiaomi.com (dạng mã băm MD5) để lấy BLE Token một lần duy nhất và không bao giờ lưu lại trên máy.",
                    en: "Your password is sent directly to account.xiaomi.com (MD5 hashed) once to retrieve the BLE Token and is never stored on device."
                ))
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)

                VStack(alignment: .leading, spacing: 6) {
                    Text(lang.text("Email / Số điện thoại (+84...) / Mi ID", en: "Email / Phone (+...) / Mi ID"))
                        .font(.caption2)
                        .foregroundColor(theme.textSecondary)
                    TextField(lang.text("Nhập tài khoản Xiaomi...", en: "Enter Xiaomi account..."), text: $usernameInput)
                        .foregroundColor(theme.textPrimary)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(lang.text("Mật khẩu", en: "Password"))
                        .font(.caption2)
                        .foregroundColor(theme.textSecondary)
                    SecureField(lang.text("Nhập mật khẩu...", en: "Enter password..."), text: $passwordInput)
                        .foregroundColor(theme.textPrimary)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
                }

                Button {
                    startPasswordLoginFlow()
                } label: {
                    Label(lang.text("Đăng nhập & Lấy mã kết nối", en: "Sign In & Fetch Key"), systemImage: "key.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButton(tint: theme.accent, prominent: true)
                .disabled(usernameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || passwordInput.isEmpty)
            }
            .padding(18)
            .liquidGlass(cornerRadius: 24, tint: .blue, tintOpacity: 0.09)

        case .loggingInPassword:
            loadingCard(lang.text(
                "Đang xác thực tài khoản với account.xiaomi.com...",
                en: "Authenticating with account.xiaomi.com..."
            ))

        case .fetchingDevices:
            loadingCard(lang.text(
                "Đăng nhập thành công! Đang lấy danh sách củ sạc từ máy chủ \(selectedRegion.rawValue.uppercased())...",
                en: "Signed in! Fetching charger list from \(selectedRegion.rawValue.uppercased()) server..."
            ))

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
            Text(lang.text("Chọn củ sạc để lưu mã kết nối:", en: "Select charger to save pairing key:"))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(theme.textPrimary)

            if devices.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundColor(theme.orangeStatus)
                    Text(lang.text(
                        "Không tìm thấy Cuktech 10 Ultra trên vùng \(selectedRegion.rawValue.uppercased()).",
                        en: "No Cuktech 10 Ultra found in region \(selectedRegion.rawValue.uppercased())."
                    ))
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.textPrimary)
                    Text(lang.text(
                        "Kiểm tra lại bạn đã chọn đúng vùng Trung Quốc (CN) và đã thêm củ sạc trong app Mi Home chưa, hoặc tắt bộ lọc 'Chỉ hiển thị củ sạc Cuktech 10 Ultra'.",
                        en: "Verify you selected China (CN) and paired the charger in Mi Home, or disable the Cuktech-only filter."
                    ))
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button(lang.text("Thử lại", en: "Try Again")) {
                        phase = .idle
                    }
                    .adaptiveGlassButton(tint: theme.accent, prominent: false)
                }
                .frame(maxWidth: .infinity)
                .padding(18)
                .liquidGlass(cornerRadius: 22, tint: .orange, tintOpacity: 0.10)
            } else {
                ForEach(devices) { dev in
                    Button {
                        onImport(dev)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: dev.isCuktech10Ultra ? "bolt.batteryblock.fill" : "cpu")
                                .font(.title2)
                                .foregroundColor(theme.accent)
                                .frame(width: 40, height: 40)
                                .background(theme.accent.opacity(theme.isDark ? 0.18 : 0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(dev.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(theme.textPrimary)
                                Text("\(dev.model) • MAC: \(dev.mac)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(theme.textSecondary)
                                Text(lang.text(
                                    "Mã kết nối: \(dev.bestBLEToken.prefix(8))••••••••",
                                    en: "Pairing Key: \(dev.bestBLEToken.prefix(8))••••••••"
                                ))
                                    .font(.caption2.monospaced())
                                    .foregroundColor(theme.greenStatus)
                            }
                            Spacer()
                            Text(lang.text("Chọn", en: "Select"))
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(theme.accent.opacity(theme.isDark ? 0.45 : 0.88), in: Capsule())
                                .foregroundColor(.white)
                        }
                        .padding(14)
                        .liquidGlass(cornerRadius: 20, tint: theme.accent, tintOpacity: 0.10, highlighted: dev.isCuktech10Ultra)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func loadingCard(_ text: String) -> some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(theme.accent)
                .scaleEffect(1.2)
            Text(text)
                .font(.caption)
                .foregroundColor(theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(30)
        .liquidGlass(cornerRadius: 22, tint: theme.accent, tintOpacity: 0.08)
    }

    private func errorCard(_ msg: String, onRetry: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundColor(theme.redStatus)
            Text(msg)
                .font(.caption)
                .foregroundColor(theme.textPrimary)
                .multilineTextAlignment(.center)
            Button(lang.text("Thử lại", en: "Try Again"), action: onRetry)
                .adaptiveGlassButton(tint: theme.accent, prominent: true)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .liquidGlass(cornerRadius: 22, tint: .red, tintOpacity: 0.14)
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
