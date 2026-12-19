#!/usr/bin/env bash
# Aekou macOS 安装包构建：release 构建 → ad-hoc 签名 .app → DMG。
#
# 当前签名形态：ad-hoc（无 Apple Developer 证书）。
#   - 本机与内部分发可用；外部用户首次打开需右键 → 打开（Gatekeeper）。
#   - 拿到 Developer ID 证书后：设 AEKOU_SIGN_IDENTITY="Developer ID
#     Application: ..."，脚本自动改用正式签名；公证（notarytool）另行接入。
#
# 用法:
#   ./build-dmg.sh            # 产出 build/dist/Aekou-<version>-macos.dmg

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"

VERSION="$(grep '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f1)"
APP="build/macos/Build/Products/Release/Aekou.app"
DIST="build/dist"
DMG="$DIST/Aekou-${VERSION}-macos.dmg"
STAGING="$(mktemp -d /tmp/aekou-dmg.XXXXXX)"
trap 'rm -rf "$STAGING"' EXIT

echo "[build-dmg] bundling embedded engine sources"
"$HERE/scripts/pack-engine.sh"

echo "[build-dmg] flutter --no-version-check build macos --release (v$VERSION)"
flutter --no-version-check build macos --release

# 签名：提供 Developer ID 身份时正式签名，否则补一次 ad-hoc 签名（防止增量更新 flutter_assets 后嵌套签名失效）
if [[ -n "${AEKOU_SIGN_IDENTITY:-}" ]]; then
  echo "[build-dmg] re-signing with: $AEKOU_SIGN_IDENTITY"
  codesign --force --deep --options runtime \
    --entitlements "$HERE/macos/Runner/Release.entitlements" \
    --sign "$AEKOU_SIGN_IDENTITY" "$APP"
else
  for fw in "$APP/Contents/Frameworks/"*.framework "$APP/Contents/Frameworks/"*.dylib; do
    [[ -e "$fw" ]] && codesign --force --sign - "$fw"
  done
  codesign --force --entitlements "$HERE/macos/Runner/Release.entitlements" --sign - "$APP"
fi

codesign --verify --deep "$APP"
echo "[build-dmg] codesign verify OK"

echo "[build-dmg] packing DMG"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
mkdir -p "$DIST"
hdiutil create -volname "Aekou" -srcfolder "$STAGING" -ov -format UDZO "$DMG" > /dev/null
hdiutil verify "$DMG" > /dev/null
echo "[build-dmg] done: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
shasum -a 256 "$DMG"
