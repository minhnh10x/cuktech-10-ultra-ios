# CUKTECH 10 Ultra — Ứng dụng iOS điều khiển củ sạc nội địa (AD1204U)

Ứng dụng iOS viết hoàn toàn bằng **Swift / SwiftUI** (không phụ thuộc thư viện bên thứ 3), kết nối trực tiếp qua **Bluetooth Low Energy (CoreBluetooth)** tới củ sạc **CUKTECH 10 GaN Charger Ultra bản nội địa Trung Quốc (`njcuk.fitting.ad1204` / `AD1204U`, PDID `0x660E`)** mà không cần mở app Mi Home sau lần lấy khóa đầu tiên.

---

## Tính năng chính

- **Kết nối BLE 100% Offline**: Cài đặt đầy đủ ngăn xếp giao thức:
  - **Layer 0**: BLE GATT Service `0xFE95` (`0004`, `0010`, `0019`, `001A`, `001B`) + tự động tìm thiết bị đã kết nối mức OS (`retrieveConnectedPeripherals`).
  - **Layer 1**: MiBLE Parcel phân mảnh & ghép gói có cơ chế ACK và khóa tuần tự chống treo chip Telink.
  - **Layer 2**: MiBLE Standard Auth (`auth_type=4`) — bắt tay 2 chiều HKDF-SHA256 + HMAC-SHA256 + mã hóa phiên **AES-128-CCM** chuẩn RFC 3610 (qua `CommonCrypto` + `CryptoKit`).
  - **Layer 3 & 4**: MIoT-BLE Spec v2 — đọc/ghi đầy đủ thuộc tính và nhận đẩy thông số trực tiếp qua `001B`.
- **Lấy BLE Token 1 lần từ Xiaomi Cloud CN**: Hỗ trợ đăng nhập QR vào máy chủ Trung Quốc đại lục (`cn` - `api.io.mi.com`) để tự động trích xuất MAC & 12-byte BLE Token, lưu an toàn trong **iOS Keychain** (không lưu mật khẩu hay cookie).
- **Dashboard thời gian thực**:
  - Đồng hồ tổng công suất (0–120W), tích lũy năng lượng phiên sạc (`Wh`).
  - 4 thẻ cổng riêng biệt (`USB-C1`, `USB-C2`, `USB-C3`, `USB-A`): Điện áp (V), Dòng (A), Công suất (W), giao thức đang đàm phán (`PD`, `PPS`, `QC`, `UFCS`, `SCP`, `FCP`, `AFC`, `5V`).
  - Biểu đồ công suất thực (Swift Charts) cho Tổng công suất và từng cổng.
  - Cảnh báo an toàn nếu Firmware cũ hơn `2.1.2_0079` (bản vá lỗi treo chip giao thức).
- **Điều khiển toàn diện**:
  - Chế độ phân bổ công suất: `AI Thông minh`, `Hệ sinh thái số`, `Đơn cổng tối đa`, `Phân bổ cân bằng`.
  - Bật/tắt độc lập từng cổng (`C1`/`C2`/`C3`/`USB-A`) & hẹn giờ tự ngắt (0–1440 phút).
  - Chế độ dòng nhỏ USB-A (4 giờ tự tắt).
  - Tùy chỉnh màn hình TFT 1.57" (thời gian tắt, ngôn ngữ Trung/Anh, tắt khi rảnh, khóa xoay).
  - Công tắc giao thức sạc nhanh theo từng cổng (`PD`/`PPS`/`UFCS`/`SCP` — hỗ trợ cả Spec v1 & v2).
  - Khôi phục mặc định (`Action 2.1`).
- **Chế độ Mô phỏng (Mock AD1204U)**: Chạy toàn bộ giao thức mã hóa/giải mã thực ngay trên máy để trải nghiệm giao diện mà chưa cần củ sạc thật.

---

## Cách tạo file `.ipa` và cài lên iPhone

Vì Apple yêu cầu **macOS + Xcode iOS SDK** để biên dịch nhị phân `arm64` đóng gói thành `.ipa`, dự án hỗ trợ sẵn 2 cách tạo `.ipa` cực kỳ nhanh:

### Cách 1: Tự động build `.ipa` miễn phí bằng GitHub Actions (Không cần máy Mac)
1. Đẩy (push) thư mục `Cuktech10Ultra-iOS` lên một repository GitHub.
2. Vào tab **Actions** → workflow **Build iOS IPA (Cuktech 10 Ultra)** sẽ tự động chạy trên máy ảo `macos-15`:
   - Tạo `.xcodeproj` bằng `XcodeGen`
   - Chạy bộ kiểm thử giao thức (`CuktechProtocolTests`) trên iOS Simulator
   - Biên dịch bản Release `arm64` và đóng gói thành **`Cuktech10Ultra.ipa`**
3. Tải file `Cuktech10Ultra-iOS-IPA` trong mục **Artifacts** của workflow vừa chạy.

### Cách 2: Build trực tiếp trên máy Mac có Xcode 15/16+
```bash
cd Cuktech10Ultra-iOS
./scripts/build_ipa.sh
# File đầu ra: build/Cuktech10Ultra.ipa
```

### Cài file `.ipa` lên iPhone
Dùng một trong các công cụ sideload phổ biến:
- **SideStore** / **AltStore** (ký bằng Apple ID miễn phí)
- **Sideloadly** (Windows/macOS)
- **TrollStore** (nếu máy hỗ trợ — cài vĩnh viễn không cần gia hạn 7 ngày)
- **ESign / Feather** (nếu có chứng chỉ doanh nghiệp / chứng chỉ Dev)

---

## Hướng dẫn kết nối lần đầu với Cuktech 10 Ultra nội địa

1. Cắm điện củ sạc và thêm vào app **Mi Home** (chọn vùng **Trung Quốc đại lục / Mainland China**) ít nhất 1 lần để sinh 12-byte BLE Token.
2. **Đóng hoàn toàn app Mi Home** (vuốt tắt đa nhiệm — vì củ sạc chỉ nhận 1 kết nối BLE tại một thời điểm).
3. Mở app **Cuktech 10 Ultra** trên iPhone → tab **Thiết bị**:
   - Chọn **Lấy BLE Token qua Xiaomi Cloud (CN)** để quét QR hoặc mở link xác nhận → chọn củ sạc `njcuk.fitting.ad1204`.
   - (Hoặc nhập thủ công 24 ký tự hex Token nếu bạn đã có sẵn).
4. Nhấn **Quét củ sạc 0xFE95 xung quanh**, chọn củ sạc của bạn và nhấn **Kết nối ngay**.
