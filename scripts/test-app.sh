#!/usr/bin/env bash
# 运行 PlayerCore 的 Swift 测试。
# 仅装了 Command Line Tools（没有完整 Xcode）时，SwiftPM 默认找不到 Testing.framework，
# 需要显式把 CLT 的 Frameworks 目录传给编译器和链接器（-F / -rpath）。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEV="$(xcode-select -p)"

if ! command -v swift >/dev/null 2>&1; then
  echo "缺少 swift，请先安装 Xcode Command Line Tools：xcode-select --install" >&2
  exit 1
fi

ARGS=(--package-path "$ROOT/player" --disable-sandbox)

if [ -d "$DEV/Library/Developer/Frameworks/Testing.framework" ]; then
  ARGS+=(-Xswiftc -F -Xswiftc "$DEV/Library/Developer/Frameworks")
  ARGS+=(-Xlinker -rpath -Xlinker "$DEV/Library/Developer/Frameworks")
  if [ -d "$DEV/Library/Developer/usr/lib" ]; then
    ARGS+=(-Xlinker -rpath -Xlinker "$DEV/Library/Developer/usr/lib")
  fi
fi

exec swift test "${ARGS[@]}"
