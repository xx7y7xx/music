#!/usr/bin/env bash
# 构建 MusicPlayer.app：swift build（release）→ 组装 .app → ad-hoc 签名 → 输出到 dist/MusicPlayer.app
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="$ROOT/player"
APP_NAME="MusicPlayer"
APP="$ROOT/dist/$APP_NAME.app"

if ! command -v swift >/dev/null 2>&1; then
  echo "缺少 swift，请先安装 Xcode Command Line Tools：xcode-select --install" >&2
  exit 1
fi

# --disable-sandbox：SwiftPM 编译 Package.swift 清单时会再套一层 sandbox-exec，
# 在某些受限环境（包括本机终端外的沙箱）会报 "sandbox_apply: Operation not permitted"；本地构建不需要这层沙箱。
echo "▸ swift build -c release"
swift build --package-path "$PKG" -c release --disable-sandbox

BIN_DIR="$(swift build --package-path "$PKG" -c release --disable-sandbox --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"
if [ ! -x "$BIN" ]; then
  echo "构建产物不存在：$BIN" >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$PKG/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$PKG/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 本地自用：ad-hoc 签名（失败要看得见，不静默）
codesign --force --sign - "$APP"

echo "✓ $APP"
