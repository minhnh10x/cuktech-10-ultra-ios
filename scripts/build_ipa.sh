#!/usr/bin/env bash
set -euo pipefail

# Build Cuktech10Ultra.ipa on macOS with Xcode 15/16+
# Usage: ./scripts/build_ipa.sh

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Lỗi: Script này cần chạy trên macOS có cài đặt Xcode."
  echo "Gợi ý: Push thư mục dự án lên GitHub để GitHub Actions (macos-15) tự động build file .ipa miễn phí."
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Đang cài đặt xcodegen qua Homebrew..."
  brew install xcodegen
fi

echo "==> 1. Tạo dự án Xcode từ project.yml..."
xcodegen generate

echo "==> 2. Biên dịch ứng dụng iOS Release (arm64, unsigned để sideload)..."
xcodebuild clean build \
  -project Cuktech10Ultra.xcodeproj \
  -scheme Cuktech10Ultra \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/Cuktech10Ultra.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Không tìm thấy $APP_PATH sau khi build."
  exit 1
fi

echo "==> 3. Đóng gói Payload/Cuktech10Ultra.app thành build/Cuktech10Ultra.ipa..."
rm -rf build/Payload build/Cuktech10Ultra.ipa
mkdir -p build/Payload
cp -R "$APP_PATH" build/Payload/Cuktech10Ultra.app
(cd build && zip -qry Cuktech10Ultra.ipa Payload)

echo "==> HOÀN TẤT: $(pwd)/build/Cuktech10Ultra.ipa"
echo "Cài lên iPhone bằng SideStore / AltStore / Sideloadly / TrollStore / ESign."
