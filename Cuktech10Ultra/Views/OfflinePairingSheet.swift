import SwiftUI
import UIKit

struct OfflinePairingSheet: View {
    let language: AppLanguage
    let targetPeripheralUUID: UUID?
    let targetMAC: String?
    let targetDisplayName: String
    let onPrepareTransport: () async -> Void
    let onSuccess: (OfflinePairingResult, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appUIStyle) private var uiStyle

    @State private var uiPhase: UIPhase = .idle
    @State private var currentStepText: String = ""
    @State private var needsButtonAttention: Bool = false
    @State private var logs: [String] = []
    @State private var showLogs: Bool = false
    @State private var copiedLogs: Bool = false
    @State private var activeTask: Task<Void, Never>?
    @State private var activePairer: CuktechOfflinePairer?

    private var lang: AppLanguage { language }
    private var theme: LiquidTheme { LiquidTheme(colorScheme: colorScheme, uiStyle: uiStyle) }

    private enum UIPhase {
        case idle
        case pairing
        case succeeded(OfflinePairingResult)
        case failed(String)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.sheetBackdrop
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        headerCard

                        switch uiPhase {
                        case .idle:
                            preparationGuideCard
                            startButton
                        case .pairing:
                            pairingProgressCard
                        case .succeeded(let result):
                            successCard(result)
                        case .failed(let message):
                            failureCard(message)
                        }

                        if !logs.isEmpty {
                            diagnosticLogCard
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(lang.text("Ghép đôi không cần Mi Home", en: "Offline Direct Pairing"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(lang.text("Đóng", en: "Close")) {
                        cancelAndClose()
                    }
                    .foregroundColor(theme.accent)
                }
            }
            .onDisappear {
                cancelActivePairing()
            }
        }
    }

    // MARK: - Header Card

    private var headerCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "bolt.shield.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(theme.accent)
                .frame(width: 46, height: 46)
                .background(theme.accent.opacity(theme.isDark ? 0.18 : 0.12), in: Circle())
                .overlay(Circle().strokeBorder(theme.accent.opacity(0.35), lineWidth: 0.9))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(lang.text("Ghép đôi trực tiếp qua Bluetooth", en: "Direct Bluetooth Pairing"))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                    Text("BETA")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.orangeStatus.opacity(theme.isDark ? 0.24 : 0.16), in: Capsule())
                        .foregroundColor(theme.orangeStatus)
                }
                Text(targetSubtitle)
                    .font(.caption2)
                    .foregroundColor(theme.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
        }
        .padding(14)
        .liquidGlass(cornerRadius: 22, tint: theme.accent, tintOpacity: 0.08)
    }

    private var targetSubtitle: String {
        if let mac = targetMAC, !mac.isEmpty {
            return "\(targetDisplayName) • \(mac)"
        }
        if targetPeripheralUUID != nil {
            return targetDisplayName
        }
        return lang.text(
            "Tự động tìm củ sạc CUKTECH 10 Ultra gần iPhone (không cần tài khoản Xiaomi)",
            en: "Auto-discovers nearby CUKTECH 10 Ultra charger (no Xiaomi account needed)"
        )
    }

    // MARK: - Idle Preparation Guide

    private var preparationGuideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(lang.text("CHUẨN BỊ TRƯỚC KHI GHÉP ĐÔI", en: "BEFORE YOU START"))
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundColor(theme.textSecondary)

            guideRow(
                step: "1",
                text: lang.text(
                    "Đóng hoàn toàn ứng dụng Mi Home trên điện thoại để củ sạc không bị giữ kết nối Bluetooth.",
                    en: "Force-close Mi Home so the charger's single Bluetooth slot is free."
                )
            )
            guideRow(
                step: "2",
                text: lang.text(
                    "Nhấn giữ nút cảm ứng trên củ sạc 5 giây cho đến khi củ sạc khởi động lại (reset Bluetooth về trạng thái chờ ghép đôi).",
                    en: "Press and hold the charger's touch button for 5 seconds until it reboots into Bluetooth pairing mode."
                )
            )
            guideRow(
                step: "3",
                text: lang.text(
                    "Đặt iPhone gần củ sạc và bấm nút bên dưới. Nếu màn hình củ sạc hiện thông báo xác nhận, chạm 1 lần vào nút cảm ứng.",
                    en: "Keep iPhone close and tap Start below. If the charger screen asks for confirmation, tap its touch button once."
                )
            )

            Divider().overlay(theme.divider)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.caption)
                    .foregroundColor(theme.orangeStatus)
                    .padding(.top, 1)
                Text(lang.text(
                    "Lưu ý: Ghép đôi trực tiếp sẽ tạo mã khóa mới ngay trên củ sạc (100% ngoại tuyến) và hủy liên kết với Mi Home. Nếu sau này muốn cập nhật firmware, bạn có thể ghép lại Mi Home bình thường.",
                    en: "Note: Direct pairing creates a new offline key on the charger and unlinks Mi Home. You can re-pair with Mi Home anytime for firmware updates."
                ))
                .font(.caption2)
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 22, tint: theme.accent, tintOpacity: 0.06)
    }

    private func guideRow(step: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(step)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(theme.accent, in: Circle())
            Text(text)
                .font(.caption)
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var startButton: some View {
        Button {
            startPairing()
        } label: {
            Label(
                lang.text("Bắt đầu ghép đôi trực tiếp", en: "Start Direct Pairing"),
                systemImage: "bolt.horizontal.fill"
            )
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 22)
        }
        .adaptiveGlassButton(tint: theme.accent, prominent: true)
    }

    // MARK: - Active Progress Card

    private var pairingProgressCard: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(needsButtonAttention ? theme.orangeStatus : theme.accent)
                .padding(.top, 6)

            Text(currentStepText)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(needsButtonAttention ? theme.orangeStatus : theme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if needsButtonAttention {
                HStack(spacing: 8) {
                    Image(systemName: "hand.tap.fill")
                        .foregroundColor(theme.orangeStatus)
                    Text(lang.text(
                        "Thử chạm 1 lần vào nút cảm ứng trên củ sạc nếu đèn/màn hình đang chờ duyệt",
                        en: "Tap the touch button on the charger once if it is waiting for approval"
                    ))
                    .font(.caption2)
                    .foregroundColor(theme.textSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.orangeStatus.opacity(theme.isDark ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                cancelActivePairing()
                uiPhase = .idle
            } label: {
                Label(lang.text("Hủy ghép đôi", en: "Cancel Pairing"), systemImage: "xmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .adaptiveGlassButton(tint: .red, prominent: false)
        }
        .padding(18)
        .liquidGlass(
            cornerRadius: 24,
            tint: needsButtonAttention ? theme.orangeStatus : theme.accent,
            tintOpacity: 0.10,
            highlighted: true
        )
    }

    // MARK: - Success Card

    private func successCard(_ result: OfflinePairingResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 28))
                    .foregroundColor(theme.greenStatus)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.text("Ghép đôi trực tiếp thành công!", en: "Direct Pairing Succeeded!"))
                        .font(.headline.weight(.bold))
                        .foregroundColor(theme.greenStatus)
                    Text(lang.text(
                        "Đã tạo mã kết nối ngoại tuyến mới ngay trên củ sạc.",
                        en: "Generated a new offline pairing key directly on the charger."
                    ))
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                infoLine(label: lang.text("Mã kết nối mới", en: "New Pairing Key"), value: result.tokenHex)
                if let mac = result.mac, !mac.isEmpty {
                    infoLine(label: "MAC", value: mac)
                }
                if let fw = result.firmwareRevision, !fw.isEmpty {
                    infoLine(label: "Firmware", value: fw)
                }
                if !result.didString.isEmpty {
                    infoLine(label: "Device ID", value: result.didString)
                }
            }
            .padding(12)
            .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))

            HStack(spacing: 10) {
                Button {
                    onSuccess(result, false)
                    dismiss()
                } label: {
                    Text(lang.text("Chỉ lưu mã", en: "Save Only"))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButton(tint: theme.accent, prominent: false)

                Button {
                    onSuccess(result, true)
                    dismiss()
                } label: {
                    Label(lang.text("Lưu & Kết nối ngay", en: "Save & Connect"), systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .adaptiveGlassButton(tint: theme.greenStatus, prominent: true)
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: theme.greenStatus, tintOpacity: 0.12, highlighted: true)
    }

    private func infoLine(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption2)
                .foregroundColor(theme.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.caption2.monospaced().weight(.semibold))
                .foregroundColor(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    // MARK: - Failure Card

    private func failureCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundColor(theme.redStatus)
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.text("Ghép đôi trực tiếp chưa thành công", en: "Direct Pairing Failed"))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.redStatus)
                    Text(message)
                        .font(.caption)
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(lang.text(
                "Gợi ý: Hãy mở phần Nhật ký chẩn đoán bên dưới và sao chép gửi lại nếu cần kiểm tra mã phản hồi thực tế của củ sạc.",
                en: "Tip: Open the Diagnostic Log below and copy it if you need to inspect the exact charger response."
            ))
            .font(.caption2)
            .foregroundColor(theme.textSecondary)

            Button {
                startPairing()
            } label: {
                Label(lang.text("Thử ghép đôi lại", en: "Try Again"), systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .adaptiveGlassButton(tint: theme.accent, prominent: true)
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, tint: theme.redStatus, tintOpacity: 0.10, highlighted: true)
    }

    // MARK: - Diagnostic Log Card

    private var diagnosticLogCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showLogs.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showLogs ? "chevron.down" : "chevron.right")
                            .font(.caption2.weight(.bold))
                        Text(lang.text("Nhật ký chẩn đoán (\(logs.count))", en: "Diagnostic Log (\(logs.count))"))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(theme.textPrimary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    UIPasteboard.general.string = logs.joined(separator: "\n")
                    copiedLogs = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        copiedLogs = false
                    }
                } label: {
                    Label(
                        copiedLogs
                            ? lang.text("Đã sao chép", en: "Copied")
                            : lang.text("Sao chép", en: "Copy"),
                        systemImage: copiedLogs ? "checkmark" : "doc.on.doc"
                    )
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(copiedLogs ? theme.greenStatus : theme.accent)
                }
                .buttonStyle(.plain)
            }

            if showLogs {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(logs.joined(separator: "\n"))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(theme.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 210)
                .padding(10)
                .background(theme.surfaceFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.surfaceBorder, lineWidth: 0.8))
            }
        }
        .padding(14)
        .liquidGlass(cornerRadius: 20, tint: theme.accent, tintOpacity: 0.05)
    }

    // MARK: - Actions

    private func startPairing() {
        cancelActivePairing()
        logs = []
        showLogs = false
        copiedLogs = false
        needsButtonAttention = false
        currentStepText = lang.text("Đang tìm và kết nối Bluetooth tới củ sạc...", en: "Searching & connecting to charger...")
        uiPhase = .pairing

        activeTask = Task {
            await onPrepareTransport()
            guard !Task.isCancelled else { return }

            let transport = CoreBluetoothTransport(
                peripheralID: targetPeripheralUUID,
                mac: targetMAC,
                scanTimeout: 14.0
            )
            let pairer = CuktechOfflinePairer(transport: transport)
            await MainActor.run {
                self.activePairer = pairer
            }

            do {
                let result = try await pairer.pair(
                    onStep: { step in
                        await MainActor.run {
                            applyStep(step)
                        }
                    },
                    onLog: { entry in
                        await MainActor.run {
                            logs.append(entry)
                        }
                    }
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.activePairer = nil
                    self.needsButtonAttention = false
                    self.uiPhase = .succeeded(result)
                }
            } catch let err as OfflinePairingError {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.activePairer = nil
                    self.needsButtonAttention = false
                    if !err.logs.isEmpty {
                        self.logs = err.logs
                    }
                    self.showLogs = true
                    self.uiPhase = .failed(err.localizedDescription)
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.activePairer = nil
                    self.needsButtonAttention = false
                    self.showLogs = true
                    self.uiPhase = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func applyStep(_ step: OfflinePairingStep) {
        switch step {
        case .connecting:
            needsButtonAttention = false
            currentStepText = lang.text("Đang tìm và kết nối Bluetooth tới củ sạc...", en: "Searching & connecting to charger...")
        case .queryingDeviceInfo:
            needsButtonAttention = false
            currentStepText = lang.text("Đang đọc trạng thái ghép đôi của củ sạc...", en: "Reading charger pairing status...")
        case .startingECDH:
            needsButtonAttention = false
            currentStepText = lang.text("Đang trao đổi khóa mã hóa ECDH P-256...", en: "Exchanging ECDH P-256 keys...")
        case .waitingButtonConfirm:
            needsButtonAttention = true
            currentStepText = lang.text("Đang chờ củ sạc xác nhận ghép đôi...", en: "Waiting for charger confirmation...")
        case .derivingKeys:
            needsButtonAttention = false
            currentStepText = lang.text("Đang tạo mã kết nối 12 byte ngoại tuyến...", en: "Deriving offline 12-byte pairing key...")
        case .sendingEncryptedDID:
            needsButtonAttention = false
            currentStepText = lang.text("Đang gửi mã định danh đã mã hóa...", en: "Sending encrypted device ID...")
        case .verifyingRegistration:
            needsButtonAttention = false
            currentStepText = lang.text("Đang xác thực hoàn tất ghép đôi...", en: "Verifying pairing completion...")
        case .succeeded(let result):
            needsButtonAttention = false
            uiPhase = .succeeded(result)
        }
    }

    private func cancelActivePairing() {
        activeTask?.cancel()
        activeTask = nil
        if let pairer = activePairer {
            activePairer = nil
            Task {
                await pairer.cancel()
            }
        }
    }

    private func cancelAndClose() {
        cancelActivePairing()
        dismiss()
    }
}
