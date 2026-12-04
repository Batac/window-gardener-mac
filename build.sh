#!/bin/bash
# 构建 窗口园丁.app —— 按芯片分成两个包：arm64（Apple Silicon）和 x86_64（Intel）
# 用法：./build.sh
set -euo pipefail
cd "$(dirname "$0")"

CACHE=".build/modulecache"
mkdir -p "$CACHE" dist
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 图标只生成一次，两个包共用
ICON="$TMP/appicon.icns"
if [ -f Resources/art/main.png ] && command -v iconutil >/dev/null; then
  mkdir -p "$TMP/app.iconset"
  for s in 16 32 64 128 256 512; do
    sips -z "$s" "$s" Resources/art/main.png --out "$TMP/app.iconset/icon_${s}x${s}.png" >/dev/null 2>&1 || true
  done
  iconutil -c icns "$TMP/app.iconset" -o "$ICON" >/dev/null 2>&1 || true
fi

build_arch() {
  local arch="$1" dir="dist/$1"
  local app="$dir/窗口园丁.app"
  rm -rf "$dir"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

  cp -R Resources/art "$app/Contents/Resources/art"
  cp Info.plist "$app/Contents/Info.plist"
  [ -f "$ICON" ] && cp "$ICON" "$app/Contents/Resources/appicon.icns"

  echo "==> 编译 $arch"
  swiftc -O -wmo -target "${arch}-apple-macos13.0" -module-cache-path "$CACHE" \
    Sources/*.swift -o "$app/Contents/MacOS/WindowGardener"

  # ad-hoc 签名（本机自用够了；对外分发需要开发者 ID + 公证）
  codesign --force --deep -s - "$app" >/dev/null 2>&1 || true

  local zip="dist/window-gardener-macos-$arch.zip"
  rm -f "$zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
  echo "    $(lipo -archs "$app/Contents/MacOS/WindowGardener")  $(du -sh "$zip" | cut -f1)"
}

build_arch arm64
if swiftc -O -wmo -target x86_64-apple-macos13.0 -module-cache-path "$CACHE" \
     Sources/*.swift -o /dev/null 2>/dev/null; then
  build_arch x86_64
else
  echo "!! 本机 SDK 不支持 x86_64，只出了 arm64"
fi

cd dist && shasum -a 256 *.zip | tee SHA256SUMS.txt
