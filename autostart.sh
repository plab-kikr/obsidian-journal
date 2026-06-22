#!/bin/bash
# 회고.app 을 로그인 시 자동 실행 등록/해제한다.
#   ./autostart.sh        → 등록(로그인 시 자동 실행) + 지금 즉시 실행
#   ./autostart.sh off    → 해제 + 종료
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.suyoung.obsidianjournal"
PLIST_SRC="$ROOT/LaunchAgent.plist"
PLIST_DST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

# 중복 방지: 기존 에이전트/인스턴스 정리
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -x ObsidianJournal 2>/dev/null || true

if [ "${1:-on}" = "off" ]; then
  rm -f "$PLIST_DST"
  echo "🚫 자동 실행 해제됨 (앱 종료). 수동 실행: open ~/Applications/회고.app"
  exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents"
cp "$PLIST_SRC" "$PLIST_DST"
# 템플릿의 __APP_BINARY__ 를 실제 앱 경로로 치환
APP_BIN="$HOME/Applications/회고.app/Contents/MacOS/ObsidianJournal"
/usr/bin/sed -i '' "s|__APP_BINARY__|$APP_BIN|" "$PLIST_DST"
launchctl bootstrap "$DOMAIN" "$PLIST_DST"
echo "✅ 로그인 시 자동 실행 등록 + 지금 실행 중"
