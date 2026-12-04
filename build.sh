#!/bin/bash
# 构建 窗口园丁.app —— 出三种包：通用（arm64 + x86_64）、Apple Silicon、Intel
# 用法：./build.sh
set -euo pipefail
cd "$(dirname "$0")"

CACHE=".build/modulecache"
mkdir -p "$CACHE" dist
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 图标只生成一次，三个包共用
ICON="$TMP/appicon.icns"
if [ -f Resources/art/main.png ] && command -v iconutil >/dev/null; then
  mkdir -p "$TMP/app.iconset"
  for s in 16 32 64 128 256 512; do
    sips -z "$s" "$s" Resources/art/main.png --out "$TMP/app.iconset/icon_${s}x${s}.png" >/dev/null 2>&1 || true
  done
  iconutil -c icns "$TMP/app.iconset" -o "$ICON" >/dev/null 2>&1 || true
fi

echo "==> 编译 arm64"
swiftc -O -wmo -target arm64-apple-macos13.0 -module-cache-path "$CACHE" \
  Sources/*.swift -o "$TMP/pet-arm64"

echo "==> 编译 x86_64"
if swiftc -O -wmo -target x86_64-apple-macos13.0 -module-cache-path "$CACHE" \
     Sources/*.swift -o "$TMP/pet-x86_64" 2>/dev/null; then
  HAVE_X86=1
  lipo -create "$TMP/pet-arm64" "$TMP/pet-x86_64" -output "$TMP/pet-universal"
else
  HAVE_X86=0
  echo "    (本机 SDK 不支持 x86_64，只出 arm64 相关包)"
fi

# package <名字> <二进制>
package() {
  local name="$1" bin="$2"
  local app="dist/$name/窗口园丁.app"
  local zip="dist/window-gardener-macos-$name.zip"
  rm -rf "dist/$name"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  cp -R Resources/art "$app/Contents/Resources/art"
  cp Info.plist "$app/Contents/Info.plist"
  [ -f "$ICON" ] && cp "$ICON" "$app/Contents/Resources/appicon.icns"
  cp "$bin" "$app/Contents/MacOS/WindowGardener"
  # ad-hoc 签名（本机自用够了；对外分发需要开发者 ID + 公证）
  codesign --force --deep -s - "$app" >/dev/null 2>&1 || true
  rm -f "$zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
  printf "    %-10s %-18s %s\n" "$name" "$(lipo -archs "$app/Contents/MacOS/WindowGardener")" "$(du -sh "$zip" | cut -f1)"
}

echo "==> 打包"
package arm64 "$TMP/pet-arm64"
[ "$HAVE_X86" = 1 ] && package x86_64 "$TMP/pet-x86_64"
[ "$HAVE_X86" = 1 ] && package universal "$TMP/pet-universal"

cd dist && shasum -a 256 *.zip > SHA256SUMS.txt && cat SHA256SUMS.txt
