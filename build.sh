#!/bin/bash
# 构建 窗口园丁.app（通用二进制：arm64 + x86_64）
# 用法：./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP="dist/窗口园丁.app"
CACHE=".build/modulecache"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$CACHE"

# 素材（26 组动作帧 + 8 种植物 + 蝴蝶，共 10 MB）
cp -R Resources/art "$APP/Contents/Resources/art"

echo "==> 编译（arm64）"
swiftc -O -wmo -target arm64-apple-macos13.0 -module-cache-path "$CACHE" \
  Sources/*.swift -o "$TMP/pet-arm64"

if swiftc -O -wmo -target x86_64-apple-macos13.0 -module-cache-path "$CACHE" \
     Sources/*.swift -o "$TMP/pet-x86_64" 2>"$TMP/x86.log"; then
  echo "==> 编译（x86_64）"
  lipo -create "$TMP/pet-arm64" "$TMP/pet-x86_64" -output "$APP/Contents/MacOS/WindowGardener"
else
  echo "==> 跳过 x86_64（本机 SDK 不支持），只出 arm64"
  cp "$TMP/pet-arm64" "$APP/Contents/MacOS/WindowGardener"
fi

cp Info.plist "$APP/Contents/Info.plist"

# 图标：拿主形象缩一套 iconset
if [ -f Resources/art/main.png ] && command -v iconutil >/dev/null; then
  mkdir -p "$TMP/app.iconset"
  for s in 16 32 64 128 256 512; do
    sips -z $s $s Resources/art/main.png --out "$TMP/app.iconset/icon_${s}x${s}.png" >/dev/null 2>&1 || true
  done
  iconutil -c icns "$TMP/app.iconset" -o "$APP/Contents/Resources/appicon.icns" >/dev/null 2>&1 || true
fi

# ad-hoc 签名（本机自用够了；对外分发需要开发者 ID + 公证）
codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true

echo "built: $APP"
du -sh "$APP"
lipo -archs "$APP/Contents/MacOS/WindowGardener" 2>/dev/null || true
