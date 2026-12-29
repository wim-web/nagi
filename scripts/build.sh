#!/bin/bash
# Nagi をオフラインでリリースビルドし、ad hoc 署名済みの build/Nagi.app を作る。
# 使い方: scripts/build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BUILD="$ROOT/build"
APP="$BUILD/Nagi.app"
ICONSET="$BUILD/Nagi.iconset"

echo "==> swift build -c release"
swift build -c release --product Nagi
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/Nagi"
[ -x "$BIN" ] || { echo "ビルド成果物が見つかりません: $BIN" >&2; exit 1; }

echo "==> アイコン生成"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
swift "$ROOT/scripts/make_icon.swift" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$BUILD/AppIcon.icns"
rm -rf "$ICONSET"

echo "==> Nagi.app 組み立て"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Nagi"
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/scripts/nagi-job" "$APP/Contents/Resources/nagi-job"
chmod +x "$APP/Contents/MacOS/Nagi" "$APP/Contents/Resources/nagi-job"

echo "==> ad hoc 署名"
codesign --force --timestamp=none --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> 自己診断（オフライン・純粋ロジックのみ）"
"$APP/Contents/MacOS/Nagi" --self-test | tail -1

echo "完成: $APP"
