#!/bin/bash
# 회고.app 번들을 빌드·조립하고 ad-hoc 서명한다.
# 사용법: ./package.sh [설치경로]   (기본: ~/Applications)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="회고"
DEST="${1:-$HOME/Applications}"
APP="$DEST/$APP_NAME.app"

echo "▶ swift build (release)…"
swift build -c release --package-path "$ROOT"
BIN="$ROOT/.build/release/ObsidianJournal"

echo "▶ assembling $APP"
mkdir -p "$DEST"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ObsidianJournal"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"

echo "▶ ad-hoc codesign"
codesign --force --deep --sign - "$APP"

echo "✅ built: $APP"
echo "   실행: open \"$APP\"   (메뉴바에 🖊 아이콘, 전역 단축키 ⌥⌘J)"
