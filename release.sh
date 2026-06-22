#!/bin/bash
# 배포용 유니버설(.app) 빌드 + zip.
# ad-hoc 서명이라 Apple 공증 전 — 다운로드한 사용자는 첫 실행 시 보안 승인 1회가 필요하다.
# 사용법: ./release.sh [버전]    예: ./release.sh 1.0.0
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="회고"
VERSION="${1:-1.0.0}"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
ZIP="$DIST/obsidian-journal-v$VERSION-macos-universal.zip"

echo "▶ 유니버설 빌드 (arm64 + x86_64)…"
swift build -c release --arch arm64 --arch x86_64 --package-path "$ROOT"
BIN="$(swift build -c release --arch arm64 --arch x86_64 --package-path "$ROOT" --show-bin-path)/ObsidianJournal"

echo "▶ 번들 조립"
rm -rf "$APP" "$ZIP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ObsidianJournal"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"

echo "▶ ad-hoc codesign"
codesign --force --deep --sign - "$APP"

echo "▶ 아키텍처: $(lipo -archs "$APP/Contents/MacOS/ObsidianJournal")"

echo "▶ zip (ditto — 서명/심볼릭 보존)"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

echo "✅ $ZIP"
