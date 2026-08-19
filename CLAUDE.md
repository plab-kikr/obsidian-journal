# CLAUDE.md — obsidian-journal

이 파일은 라우터다. 구조·빌드·vault 경로 규칙은 `README.md` 가 이미 설명하니 여기 옮기지 않는다.

## 먼저 읽을 것

| 작업 | 읽을 곳 |
| --- | --- |
| 파일 역할 파악, 빌드·설치·제거 | `README.md` (§구조, §빌드 & 설치) |
| vault 경로 해석 순서 | `README.md` §vault 경로 설정 |
| 과거 기능 설계 의도 | `docs/design/` |
| 과거 작업 계획 | `docs/plans/` |
| 아키텍처 결정과 버린 대안 | `docs/decisions/` |

## 이 레포의 함정

- **`swift test` 는 Xcode 전체 설치가 필요하다.** Command Line Tools 만 있으면 `no such module 'XCTest'` 로 실패한다. 이때 빌드가 깨진 게 아니다. 쓰기 로직만 확인하려면 `.build/release/ObsidianJournal --selftest` 를 쓴다. (`9e31c1e`)
- **테스트 가능한 코드는 `Sources/JournalCore/` 에만 있다.** `Sources/ObsidianJournal/` 은 AppKit·SwiftUI 의존이라 XCTest 로 덮이지 않는다. 로직을 추가할 때는 `JournalCore` 에 두고 GUI 층에서 호출한다. GUI 층에 로직을 넣으면 회귀를 잡을 방법이 없어진다.

## 깨뜨리면 안 되는 것 (invariant)

- 앱은 사용자의 실제 Obsidian vault 에 **의미상 append 만** 한다. 다만 구현은 O_APPEND 가 아니다. `JournalStore.append` 는 파일 전체를 읽어 메모리에서 고친 뒤 `content.write(toFile:atomically:)` 로 통째로 다시 쓴다(`JournalStore.swift:61-68`). 손상이 일어날 수 있는 지점이 바로 여기다. `# 잡생각` 헤딩 삽입 로직을 바꿀 때는 재작성된 내용에 기존 노트가 전부 남아 있는지 확인한다. 사용자의 실제 일기라 복구할 방법이 없다.
- streak 과 히트맵은 별도 상태 파일 없이 vault 의 `mood::` 마커에서 도출한다. 캐시나 상태 파일을 새로 만들지 않는다. 이 레포는 vault 를 단일 진실 원천으로 삼는다.

## 릴리스

- `./package.sh [설치경로]` 로컬 설치용. 기본 `~/Applications`, ad-hoc 서명.
- `./release.sh [버전]` 배포용 유니버설(arm64 + x86_64) 빌드에 zip. Apple 공증 전이라 다운로드 사용자는 첫 실행 시 보안 승인이 한 번 필요하다.
- 개인 레포다. PR assignee 는 `acnzel`.
