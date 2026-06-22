# 회고 v1.1 — 습관 기능 설계 (저녁 알림 · 연속기록 · 히트맵)

작성일: 2026-06-22
대상: `obsidian-journal` (회고.app)

## 1. 목적

회고를 **나의 일상 도구로 더 깊게** 만든다. 1차 목표는 **꾸준히 쓰게(습관 형성)**.
습관 루프 = 신호(cue) → 행동 → 동기(motivation) 를 앱에 심는다:

- **신호**: 매일 정해진 시각의 스마트 저녁 알림
- **동기**: 연속기록(streak) + 잔디 히트맵 + 메뉴바 배지
- **마찰 감소**: 기존 ⌥⌘J 단축키를 사용자가 **인지**할 수 있게 노출

## 2. 범위 (v1.1)

포함:
1. 스마트 저녁 알림 (기본 ON / 21:00, 그날 이미 썼으면 스킵)
2. 연속기록(streak) 계산 + 메뉴바 배지
3. 컴팩트 잔디 히트맵 (팝오버 하단, 최근 8주)
4. 상태아이콘 우클릭 메뉴 (streak 표시 / 알림 프리셋 / 종료)
5. 단축키 ⌥⌘J 인지 노출 (팝오버 + 메뉴)

명시적 제외 (YAGNI / 후속):
- 단축키 커스터마이즈 recorder (기본값으로 충분 → 인지만). 후속에 `KeyboardShortcuts` 라이브러리로 검토.
- 별도 설정창 — 우클릭 메뉴로 대체.
- 알림 시각 자유 시간 피커 — 프리셋(20/21/22시 + 끄기)만.
- 별도 히트맵 전체 창 — 팝오버 미니 히트맵으로 충분. 거슬리면 그때 분리.
- Apple 공증, 다중 vault, 최고기록/총합 통계 확장.

## 3. 결정 로그 (ADR)

| # | 결정 | 근거 |
|---|---|---|
| 1 | **진실의 출처 = vault (A안)**. streak·히트맵·스마트알림 모두 vault 스캔으로 도출, 별도 상태 없음 | 드리프트 0, 재설치·다기기(iCloud)에 강함, "vault=진실, 앱=얇은 입력층" 철학 일치 |
| 2 | "쓴 날" 신호 = 노트의 **`mood::` 마커** | 이 마커는 앱만 씀 → 깨끗한 작성 신호 (데일리 노트만 있고 일기 안 쓴 날 제외) |
| 3 | 알림은 **인앱 타이머**(반복 트리거 아님) | 항상 상주(LaunchAgent)하므로, 발화 시 `wroteToday` 확인 후에만 발송 = 스마트 스킵 구현 |
| 4 | 알림 **기본 ON / 21:00** | 습관 형성 목표에 부합. 거부 시 no-op + 메뉴 표시 |
| 5 | 단축키 **커스터마이즈 안 함, 인지만** | "기본 세팅으로 충분", 의존성 0 유지 |
| 6 | 설정 영속 = **UserDefaults** (vault 경로만 기존 config 파일) | 앱 환경설정의 표준, 단순 |

## 4. 아키텍처 & 컴포넌트

**신규 3개:**

| 파일 | 역할 | 의존 |
|---|---|---|
| `StreakStore.swift` | vault 스캔 → `journaledDates: Set<Date>`, `currentStreak: Int`, `wroteToday: Bool`. 메모리 캐시, 명시적 `refresh()` | `JournalStore.resolveVault()` |
| `ReminderScheduler.swift` | 알림 권한 요청 + 인앱 타이머 + 발화 시 스마트 스킵 후 발송 + 재예약 | `StreakStore`, `Prefs` |
| `Prefs.swift` | `UserDefaults` 래퍼 (reminderEnabled/Hour/Minute) | — |

**기존 수정:**
- `AppDelegate.swift` — 우클릭 메뉴, 메뉴바 배지 갱신, `UNUserNotificationCenterDelegate`(알림 탭→팝오버), StreakStore/ReminderScheduler 와이어링, `didWake` 재예약
- `JournalView.swift` — streak 배지 + 미니 히트맵 + 단축키 힌트, 저장 후 `StreakStore.refresh()` 호출
- `main.swift` / `SelfTest.swift` — `--streaktest` 플래그 추가
- `README.md` — 기능/단축키 안내 갱신

## 5. 데이터 흐름 (단일 방향)

```
앱 실행 ─┐
저장(append) ─┼─→ StreakStore.refresh() (vault 스캔) ─→ 메뉴바 배지 + 팝오버 갱신
알림 발화 ─┘                                    └─→ wroteToday? → (안 썼으면) 알림 발송
알림 탭 ─→ 팝오버 열기
우클릭 ─→ 메뉴(streak / 알림 20·21·22시·끄기 / 종료)
설정 변경(메뉴) ─→ Prefs 저장 ─→ ReminderScheduler 재예약
```

## 6. 도메인 계약 (정확한 정의)

**작성일 판정**: 로컬 날짜 `d` 에 대해 `journaled(d)` = `<vault>/<d:yyyy-MM-dd>.md` 파일 내용에 문자열 `mood::` 포함.

**streak 정의** (로컬 시간대, `Calendar.current`, day 단위):
- `wroteToday = journaled(today)`
- `anchor = wroteToday ? today : yesterday`
- `journaled(anchor) == false` (오늘·어제 모두 미작성) → `currentStreak = 0`
- 그 외 → `anchor` 부터 하루씩 뒤로 가며 `journaled` 가 연속 true 인 일수
- 의미: 오늘 안 썼어도 어제까지의 연속을 "살아있는 streak" 으로 보여줌(오늘 쓰면 이어짐). 이틀 비면 끊김.

**journaledDates**: `mood::` 마커를 가진 모든 로컬 날짜 집합. 히트맵이 최근 8주를 이 집합으로 칠함, 오늘 칸 강조.

**알림 발화 판정**: `shouldRemind(enabled, wroteToday) = enabled && !wroteToday` (순수함수).

**다음 발화 시각**: `nextFire(after:hour:minute:)` = `after` 직후의 `hour:minute` 시각 — 오늘 그 시각이 아직 안 지났으면 오늘, 지났으면 내일 (순수함수, 날짜 주입 가능).

## 7. UX 표면

**① 팝오버** (입력 주역 + 동기 액센트)
```
6월 22일 (월)  🔥5일   😄🙂●😐😔😫     ← 날짜 + streak 배지 + 기분
에너지 ●●●○○
💭 (오늘의 질문)
[ 자유 일기 텍스트에디터 ]
최근 8주
▫▪▪▫▪▪▪▪ / ▪▪▫▪▪▪▪▪ / …  (8주×7일, 오늘 강조)
⌥⌘J 로 빠르게 열기              저장 ⌘↵   ← 단축키 인지 + 저장
```

**② 메뉴바 배지**: 아이콘 옆 연속일수, `streak ≥ 1` 일 때만 숫자 표시.

**③ 상태아이콘 우클릭 메뉴** (설정창 대체):
```
회고 열기            ⌥⌘J        ← 좌클릭도 동일 (단축키 인지)
─────────
🔥 연속 5일
📓 이번 달 12일 기록
─────────
저녁 알림 ▸  ✓21:00 / 20:00 / 22:00 / 끄기   ← 프리셋 라디오
─────────
종료                 ⌘Q
```
- 좌클릭 = 팝오버, 우클릭 = 메뉴.
- 권한 거부 시 "저녁 알림 ▸ (권한 필요)".

## 8. 알림 메커니즘 & 권한

- 프레임워크: `UserNotifications` (`UNUserNotificationCenter`), 로컬 알림.
- 첫 실행 시 권한 1회 요청(`.alert, .sound`). 기본 ON / 21:00.
- 인앱 타이머: `nextFire` 계산 → 발화 시 `StreakStore.refresh()` 후 `shouldRemind` 참이면 `UNNotificationRequest`(즉시 전달) 발송 → 다음날 재예약.
- 재예약 트리거: 앱 실행, 발화 직후, `NSWorkspace.didWakeNotification`(절전 복귀), Prefs 변경.
- 알림 탭 → `UNUserNotificationCenterDelegate.didReceive` → 팝오버 열기. 포그라운드여도 `willPresent` 으로 배너 표시.
- 한계(수용): 그 시각 앱을 꺼놨으면 그날 미발송. 절전 중이면 깬 직후 발송.

## 9. 영속 (Prefs / UserDefaults)

| 키 | 타입 | 기본 |
|---|---|---|
| `reminderEnabled` | Bool | `true` |
| `reminderHour` | Int | `21` |
| `reminderMinute` | Int | `0` |

vault 경로는 기존 `~/.config/obsidian-journal/vault` 유지(변경 없음).

## 10. 에러 처리

- vault 미해석 → streak 0·히트맵 빈칸·메뉴 "vault 미설정". 저장은 기존 alert.
- 알림 권한 거부 → 알림 비활성 + 메뉴 "(권한 필요)" 표시.
- 깨진/파싱불가 파일 → 해당 날 미작성 취급, 크래시 없음.
- 시계 변경/날짜 롤오버 → 매 발화·실행 시 `nextFire` 재계산.

## 11. 테스트 전략

GUI/알림 없이 **순수함수 + CLI 플래그**로 검증 (기존 `--selftest` 패턴 확장):

- `--streaktest`: 임시 vault(`JOURNAL_VAULT`)에 날짜 노트(`mood::` 유무) 생성 → 검증 케이스:
  - 오늘 포함 N일 연속 → `currentStreak=N`, `wroteToday=true`
  - 어제까지 연속, 오늘 빈 → `currentStreak=어제까지`, `wroteToday=false`
  - 중간 갭 → streak 끊김
  - 빈 vault → `currentStreak=0`
- 순수함수: `shouldRemind(enabled, wroteToday)`, `nextFire(after:hour:minute:)` 단위 테스트.
- 실제 알림 전달은 헤드리스 불가 → 판단 로직만 자동화, 알림 전달은 수동 QA.
- 기존 `--selftest`(쓰기 로직), `--resolve`(vault 해석) 유지.

## 12. Residual / 향후

- 단축키 커스터마이즈 (`KeyboardShortcuts` 라이브러리, 의존성 1개 수반)
- 히트맵 전체 보기 별창 (팝오버가 비좁아지면)
- "쌓인 걸 돌아보기" 통찰 트랙: N달 전 오늘 resurfacing, 기분·에너지 추이 차트, 검색
- Apple 공증(notarization)으로 무마찰 배포
