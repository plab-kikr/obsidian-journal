# 회고 v1.1 습관 기능 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 회고 앱에 스마트 저녁 알림·연속기록(streak)·잔디 히트맵·단축키 인지를 추가해 "꾸준히 쓰는" 습관을 돕는다.

**Architecture:** 순수 로직(vault 스캔→streak, 알림 판정, 설정)을 테스트 가능한 라이브러리 타깃 `JournalCore`로 분리하고, AppKit/SwiftUI UI와 알림 스케줄러는 실행 타깃 `ObsidianJournal`에 둔다. "쓴 날" 진실은 항상 vault의 `mood::` 마커에서 도출(별도 상태 없음).

**Tech Stack:** Swift 5.9, SwiftUI + AppKit, UserNotifications, UserDefaults, Carbon hotkey(기존), XCTest(SPM test target).

## Global Constraints

- 플랫폼: macOS 13+ (`platforms: [.macOS(.v13)]`)
- 외부 의존성 0 유지 (SPM 서드파티 패키지 추가 금지)
- "쓴 날" 신호 = 노트 내용에 문자열 `mood::` 포함 (앱만 쓰는 마커)
- 시간 계산은 로컬 시간대 `Calendar.current` 기준, day 비교는 `startOfDay`
- 알림 기본값: enabled=true, hour=21, minute=0
- vault 경로는 기존 `JournalStore.resolveVault()`(env → `~/.config/obsidian-journal/vault` → iCloud 자동탐지)만 사용
- 실행 타깃 product 이름은 `ObsidianJournal` 유지 (`package.sh`/`release.sh`/`autostart.sh`가 `.build/release/ObsidianJournal` 경로 의존)
- 모든 커밋 메시지 끝에 트레일러 `Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>` 를 붙인다 (repo 관례). 아래 커밋 단계는 간결성을 위해 트레일러를 생략 표기하나 실제론 포함한다.
- 테스트는 `swift test`(XCTest)로 수행. 기존 `--selftest`/`--resolve` CLI 플래그는 유지(배포 바이너리 수동 점검용). 스펙의 "--streaktest CLI" 아이디어는 XCTest 타깃으로 대체한다.

---

### Task 1: 패키지를 JournalCore 라이브러리 + 테스트 타깃으로 재구성

기존 단일 실행 타깃을, 테스트 가능한 `JournalCore` 라이브러리 + `ObsidianJournal` 실행 타깃 + `JournalCoreTests` 테스트 타깃으로 분리한다. `JournalStore`를 `JournalCore`로 이동하고 사용 멤버를 `public`으로 연다. 기존 쓰기 로직을 XCTest로 포팅해 구조가 동작함을 증명한다.

**Files:**
- Modify: `Package.swift`
- Move: `Sources/ObsidianJournal/JournalStore.swift` → `Sources/JournalCore/JournalStore.swift` (public 화)
- Modify: `Sources/ObsidianJournal/JournalView.swift` (상단 `import JournalCore`)
- Modify: `Sources/ObsidianJournal/SelfTest.swift` (상단 `import JournalCore`)
- Modify: `Sources/ObsidianJournal/main.swift` (상단 `import JournalCore`)
- Create: `Tests/JournalCoreTests/JournalStoreTests.swift`

**Interfaces:**
- Produces: 라이브러리 `JournalCore`가 `public enum JournalStore { public static func resolveVault() -> String?; @discardableResult public static func append(text:String, mood:String, energy:Int) -> String?; public static func todayStamp() -> String }` 노출. 이후 모든 타깃이 `import JournalCore`로 사용.

- [ ] **Step 1: Package.swift를 3-타깃 구조로 교체**

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ObsidianJournal",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "JournalCore", path: "Sources/JournalCore"),
        .executableTarget(
            name: "ObsidianJournal",
            dependencies: ["JournalCore"],
            path: "Sources/ObsidianJournal"
        ),
        .testTarget(
            name: "JournalCoreTests",
            dependencies: ["JournalCore"],
            path: "Tests/JournalCoreTests"
        ),
    ]
)
```

- [ ] **Step 2: JournalStore.swift를 JournalCore로 이동하고 public 화**

```bash
mkdir -p Sources/JournalCore Tests/JournalCoreTests
git mv Sources/ObsidianJournal/JournalStore.swift Sources/JournalCore/JournalStore.swift
```

이동한 파일에서 외부(실행 타깃)가 쓰는 3개 멤버에 `public`을 붙인다. `enum JournalStore` → `public enum JournalStore`, 그리고:

```swift
public static func resolveVault() -> String? {
```
```swift
    @discardableResult
    public static func append(text: String, mood: String, energy: Int) -> String? {
```
```swift
    public static func todayStamp() -> String { stamp("yyyy-MM-dd") }
```

나머지 멤버(`nowHM`, `insertUnderJabsaenggak`, `newNoteTemplate`, `prevNavLine`, `autodetectObsidianVault`, `home`, `stamp`, `entryBlock`)는 internal 유지. (단 `insertUnderJabsaenggak`/`prevNavLine`/`todayStamp`는 테스트에서 `@testable import`로 접근 가능하므로 public 불필요.)

- [ ] **Step 3: 실행 타깃 파일에 import 추가**

`Sources/ObsidianJournal/JournalView.swift`, `SelfTest.swift`, `main.swift` 각 파일 최상단(다른 import 아래)에 한 줄 추가:

```swift
import JournalCore
```

(`AppDelegate.swift`는 이 시점엔 JournalCore 심볼을 직접 안 쓰므로 생략. 이후 Task에서 추가.)

- [ ] **Step 4: 실패하는 테스트 작성 — 쓰기 로직 포팅**

`Tests/JournalCoreTests/JournalStoreTests.swift`:

```swift
import XCTest
@testable import JournalCore

final class JournalStoreTests: XCTestCase {
    private var tmp: String!

    override func setUp() {
        tmp = NSTemporaryDirectory() + "jstore-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        setenv("JOURNAL_VAULT", tmp, 1)
    }
    override func tearDown() {
        unsetenv("JOURNAL_VAULT")
        try? FileManager.default.removeItem(atPath: tmp)
    }

    func test_노트없으면_템플릿생성하고_잡생각에_기록() {
        let path = JournalStore.append(text: "첫 일기", mood: "🙂", energy: 4)
        XCTAssertNotNil(path)
        let content = try! String(contentsOfFile: path!, encoding: .utf8)
        XCTAssertTrue(content.contains("# 잡생각"))
        XCTAssertTrue(content.contains("# 사이드"))
        XCTAssertTrue(content.contains("mood:: 🙂"))
        // 잡생각이 사이드보다 앞
        let j = content.range(of: "# 잡생각")!.lowerBound
        let s = content.range(of: "# 사이드")!.lowerBound
        XCTAssertTrue(j < s)
    }

    func test_두번저장하면_잡생각에_누적() {
        _ = JournalStore.append(text: "하나", mood: "🙂", energy: 3)
        let path = JournalStore.append(text: "둘", mood: "😄", energy: 5)!
        let content = try! String(contentsOfFile: path, encoding: .utf8)
        XCTAssertEqual(content.components(separatedBy: "mood::").count - 1, 2)
    }
}
```

- [ ] **Step 5: 테스트 실패 확인 (빌드 에러 = 구조 미완성)**

Run: `swift test`
Expected: 컴파일/실패 — 아직 타깃 구조나 public 화가 어긋나면 에러. 통과할 때까지 Step 1~3 점검.

- [ ] **Step 6: 빌드·테스트 통과 확인**

Run: `swift build && swift test`
Expected: `JournalStoreTests` 2개 PASS. `swift build`로 실행 타깃도 컴파일됨.

- [ ] **Step 7: 배포 바이너리 회귀 확인 (경로 불변 증명)**

Run: `swift build -c release && JOURNAL_VAULT=/tmp/t1 .build/release/ObsidianJournal --selftest`
Expected: `RESULT: PASS ✅` (product 경로 `.build/release/ObsidianJournal` 유지 확인)

- [ ] **Step 8: Commit**

```bash
git add Package.swift Sources Tests
git commit -m "refactor: JournalCore 라이브러리 + 테스트 타깃 분리 (JournalStore 이동)"
```

---

### Task 2: StreakStore — vault 스캔으로 작성일·streak 도출

vault의 `YYYY-MM-DD.md` 중 `mood::` 마커를 가진 날짜를 모아 `journaledDates`, `wroteToday`, `currentStreak`를 계산한다. 순수 로직이라 XCTest로 완전 검증.

**Files:**
- Create: `Sources/JournalCore/StreakStore.swift`
- Create: `Tests/JournalCoreTests/StreakStoreTests.swift`

**Interfaces:**
- Consumes: 없음 (vault 경로는 호출자가 주입)
- Produces: `public final class StreakStore { public init(calendar: Calendar = .current); public private(set) var journaledDates: Set<Date>; public private(set) var currentStreak: Int; public private(set) var wroteToday: Bool; public func refresh(vault: String?, today: Date = Date()) }`. (내부 static `computeStreak`/`scanJournaledDates`는 `@testable`로 검증)

- [ ] **Step 1: 실패하는 테스트 작성**

`Tests/JournalCoreTests/StreakStoreTests.swift`:

```swift
import XCTest
@testable import JournalCore

final class StreakStoreTests: XCTestCase {
    private var tmp: String!
    private var cal: Calendar!

    override func setUp() {
        tmp = NSTemporaryDirectory() + "streak-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
    }
    override func tearDown() { try? FileManager.default.removeItem(atPath: tmp) }

    private func writeNote(_ ymd: String, mood: Bool) {
        let body = mood
            ? "# 잡생각\n**12:00**  `mood:: 🙂` · `energy:: 3`\n오늘.\n\n# 사이드\n"
            : "# 잡생각\n\n# 사이드\n"
        try? body.write(toFile: tmp + "/\(ymd).md", atomically: true, encoding: .utf8)
    }
    private func date(_ ymd: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd"
        return f.date(from: ymd)!
    }

    func test_오늘포함_3일연속() {
        ["2026-06-20", "2026-06-21", "2026-06-22"].forEach { writeNote($0, mood: true) }
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertTrue(s.wroteToday)
        XCTAssertEqual(s.currentStreak, 3)
    }

    func test_어제까지연속_오늘빈() {
        writeNote("2026-06-20", mood: true)
        writeNote("2026-06-21", mood: true)
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertFalse(s.wroteToday)
        XCTAssertEqual(s.currentStreak, 2)
    }

    func test_갭으로_끊김() {
        writeNote("2026-06-19", mood: true)   // 갭: 20 없음
        writeNote("2026-06-21", mood: true)
        writeNote("2026-06-22", mood: true)
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertEqual(s.currentStreak, 2)   // 21,22
    }

    func test_이틀비면_0() {
        writeNote("2026-06-19", mood: true)   // 20,21,22 없음
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertEqual(s.currentStreak, 0)
        XCTAssertFalse(s.wroteToday)
    }

    func test_데일리노트있어도_mood없으면_미작성() {
        writeNote("2026-06-22", mood: false)
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertFalse(s.wroteToday)
        XCTAssertEqual(s.currentStreak, 0)
        XCTAssertTrue(s.journaledDates.isEmpty)
    }

    func test_빈vault_0() {
        let s = StreakStore(calendar: cal)
        s.refresh(vault: tmp, today: date("2026-06-22"))
        XCTAssertEqual(s.currentStreak, 0)
    }
}
```

- [ ] **Step 2: 테스트 실패 확인**

Run: `swift test --filter StreakStoreTests`
Expected: FAIL — "cannot find 'StreakStore' in scope"

- [ ] **Step 3: StreakStore 구현**

`Sources/JournalCore/StreakStore.swift`:

```swift
import Foundation

/// vault 의 YYYY-MM-DD.md 중 `mood::` 마커를 가진 날짜에서 streak 을 도출한다.
/// 별도 영속 상태 없음 — 항상 vault 가 진실.
public final class StreakStore {
    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public private(set) var journaledDates: Set<Date> = []
    public private(set) var currentStreak: Int = 0
    public private(set) var wroteToday: Bool = false

    public func refresh(vault: String?, today: Date = Date()) {
        journaledDates = Self.scanJournaledDates(vault: vault, calendar: calendar)
        let todayStart = calendar.startOfDay(for: today)
        wroteToday = journaledDates.contains(todayStart)
        currentStreak = Self.computeStreak(journaledDates: journaledDates, today: today, calendar: calendar)
    }

    /// YYYY-MM-DD.md 데일리 노트만 읽어(파일명 패턴으로 한정) `mood::` 포함 날짜 집합 반환.
    static func scanJournaledDates(vault: String?, calendar: Calendar) -> Set<Date> {
        guard let vault,
              let names = try? FileManager.default.contentsOfDirectory(atPath: vault) else { return [] }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = calendar.timeZone
        fmt.dateFormat = "yyyy-MM-dd"

        var result = Set<Date>()
        for name in names where name.hasSuffix(".md") {
            let stem = String(name.dropLast(3))
            guard let date = fmt.date(from: stem) else { continue }  // 데일리 노트만
            let path = (vault as NSString).appendingPathComponent(name)
            guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
            if content.contains("mood::") {
                result.insert(calendar.startOfDay(for: date))
            }
        }
        return result
    }

    /// 오늘(쓴 경우) 또는 어제(오늘 빈 경우)를 anchor 로 연속 작성일 수 계산. 이틀 비면 0.
    static func computeStreak(journaledDates: Set<Date>, today: Date, calendar: Calendar) -> Int {
        let todayStart = calendar.startOfDay(for: today)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart)!
        let anchor: Date
        if journaledDates.contains(todayStart) {
            anchor = todayStart
        } else if journaledDates.contains(yesterday) {
            anchor = yesterday
        } else {
            return 0
        }
        var count = 0
        var cursor = anchor
        while journaledDates.contains(cursor) {
            count += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        return count
    }
}
```

- [ ] **Step 4: 테스트 통과 확인**

Run: `swift test --filter StreakStoreTests`
Expected: 6개 PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/JournalCore/StreakStore.swift Tests/JournalCoreTests/StreakStoreTests.swift
git commit -m "feat: StreakStore — vault mood:: 마커로 연속기록 도출"
```

---

### Task 3: ReminderLogic — 알림 판정 순수함수

알림을 보낼지(`shouldRemind`)와 다음 발화 시각(`nextFire`)을 순수함수로 둔다. 스케줄러(Task 5)가 이를 호출.

**Files:**
- Create: `Sources/JournalCore/ReminderLogic.swift`
- Create: `Tests/JournalCoreTests/ReminderLogicTests.swift`

**Interfaces:**
- Produces: `public enum ReminderLogic { public static func shouldRemind(enabled: Bool, wroteToday: Bool) -> Bool; public static func nextFire(after: Date, hour: Int, minute: Int, calendar: Calendar = .current) -> Date }`

- [ ] **Step 1: 실패하는 테스트 작성**

`Tests/JournalCoreTests/ReminderLogicTests.swift`:

```swift
import XCTest
@testable import JournalCore

final class ReminderLogicTests: XCTestCase {
    private func cal() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }
    private func dt(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal().timeZone; f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    func test_shouldRemind() {
        XCTAssertTrue(ReminderLogic.shouldRemind(enabled: true, wroteToday: false))
        XCTAssertFalse(ReminderLogic.shouldRemind(enabled: true, wroteToday: true))
        XCTAssertFalse(ReminderLogic.shouldRemind(enabled: false, wroteToday: false))
    }

    func test_nextFire_오늘시각_아직안지남() {
        let fire = ReminderLogic.nextFire(after: dt("2026-06-22 09:00"), hour: 21, minute: 0, calendar: cal())
        XCTAssertEqual(fire, dt("2026-06-22 21:00"))
    }

    func test_nextFire_오늘시각_이미지남_내일() {
        let fire = ReminderLogic.nextFire(after: dt("2026-06-22 22:00"), hour: 21, minute: 0, calendar: cal())
        XCTAssertEqual(fire, dt("2026-06-23 21:00"))
    }
}
```

- [ ] **Step 2: 테스트 실패 확인**

Run: `swift test --filter ReminderLogicTests`
Expected: FAIL — "cannot find 'ReminderLogic'"

- [ ] **Step 3: ReminderLogic 구현**

`Sources/JournalCore/ReminderLogic.swift`:

```swift
import Foundation

public enum ReminderLogic {
    /// 알림 발송 여부: 켜져 있고 오늘 아직 안 썼을 때만.
    public static func shouldRemind(enabled: Bool, wroteToday: Bool) -> Bool {
        enabled && !wroteToday
    }

    /// `after` 직후의 hour:minute 시각. 오늘 그 시각이 아직 안 지났으면 오늘, 지났으면 내일.
    public static func nextFire(after: Date, hour: Int, minute: Int, calendar: Calendar = .current) -> Date {
        let todayFire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: after)!
        return todayFire > after ? todayFire : calendar.date(byAdding: .day, value: 1, to: todayFire)!
    }
}
```

- [ ] **Step 4: 테스트 통과 확인**

Run: `swift test --filter ReminderLogicTests`
Expected: 3개 PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/JournalCore/ReminderLogic.swift Tests/JournalCoreTests/ReminderLogicTests.swift
git commit -m "feat: ReminderLogic — shouldRemind/nextFire 순수함수"
```

---

### Task 4: Prefs — UserDefaults 설정 래퍼

알림 켜짐/시각을 `UserDefaults`에 저장. 기본값 등록.

**Files:**
- Create: `Sources/JournalCore/Prefs.swift`
- Create: `Tests/JournalCoreTests/PrefsTests.swift`

**Interfaces:**
- Produces: `public final class Prefs { public init(defaults: UserDefaults = .standard); public var reminderEnabled: Bool; public var reminderHour: Int; public var reminderMinute: Int }`

- [ ] **Step 1: 실패하는 테스트 작성**

`Tests/JournalCoreTests/PrefsTests.swift`:

```swift
import XCTest
@testable import JournalCore

final class PrefsTests: XCTestCase {
    private func freshSuite() -> UserDefaults {
        UserDefaults(suiteName: "prefs-test-\(UUID().uuidString)")!
    }

    func test_기본값() {
        let p = Prefs(defaults: freshSuite())
        XCTAssertTrue(p.reminderEnabled)
        XCTAssertEqual(p.reminderHour, 21)
        XCTAssertEqual(p.reminderMinute, 0)
    }

    func test_저장_읽기() {
        let p = Prefs(defaults: freshSuite())
        p.reminderHour = 20
        p.reminderEnabled = false
        XCTAssertEqual(p.reminderHour, 20)
        XCTAssertFalse(p.reminderEnabled)
    }
}
```

- [ ] **Step 2: 테스트 실패 확인**

Run: `swift test --filter PrefsTests`
Expected: FAIL — "cannot find 'Prefs'"

- [ ] **Step 3: Prefs 구현**

`Sources/JournalCore/Prefs.swift`:

```swift
import Foundation

public final class Prefs {
    private let defaults: UserDefaults

    private enum Keys {
        static let reminderEnabled = "reminderEnabled"
        static let reminderHour = "reminderHour"
        static let reminderMinute = "reminderMinute"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.reminderEnabled: true,
            Keys.reminderHour: 21,
            Keys.reminderMinute: 0,
        ])
    }

    public var reminderEnabled: Bool {
        get { defaults.bool(forKey: Keys.reminderEnabled) }
        set { defaults.set(newValue, forKey: Keys.reminderEnabled) }
    }
    public var reminderHour: Int {
        get { defaults.integer(forKey: Keys.reminderHour) }
        set { defaults.set(newValue, forKey: Keys.reminderHour) }
    }
    public var reminderMinute: Int {
        get { defaults.integer(forKey: Keys.reminderMinute) }
        set { defaults.set(newValue, forKey: Keys.reminderMinute) }
    }
}
```

- [ ] **Step 4: 테스트 통과 확인**

Run: `swift test`
Expected: 전체 PASS (JournalStore/Streak/ReminderLogic/Prefs)

- [ ] **Step 5: Commit**

```bash
git add Sources/JournalCore/Prefs.swift Tests/JournalCoreTests/PrefsTests.swift
git commit -m "feat: Prefs — UserDefaults 알림 설정 래퍼"
```

---

### Task 5: ReminderScheduler — 알림 권한 + 인앱 타이머

`UserNotifications` 권한 요청 + 매일 지정 시각 타이머. 발화 시 streak 갱신 후 `shouldRemind`면 즉시 알림 발송, 다음날 재예약. 알림 탭 → 팝오버. 발화 판정 로직은 Task 3에서 검증됨(여기선 와이어링 + 수동 QA).

**Files:**
- Create: `Sources/ObsidianJournal/ReminderScheduler.swift`

**Interfaces:**
- Consumes: `Prefs`, `StreakStore`, `JournalStore.resolveVault`, `ReminderLogic` (from JournalCore)
- Produces: `final class ReminderScheduler: NSObject, UNUserNotificationCenterDelegate { init(prefs:StreakStore... )... ; func start(); @objc func reschedule() }`

- [ ] **Step 1: ReminderScheduler 구현**

`Sources/ObsidianJournal/ReminderScheduler.swift`:

```swift
import AppKit
import UserNotifications
import JournalCore

/// 매일 지정 시각에 (오늘 안 썼으면) 로컬 알림을 보낸다.
/// 앱이 상주(LaunchAgent)하는 전제 — 인앱 타이머로 스마트 스킵 구현.
final class ReminderScheduler: NSObject, UNUserNotificationCenterDelegate {
    private let prefs: Prefs
    private let streak: StreakStore
    private let resolveVault: () -> String?
    private let onOpen: () -> Void
    private var timer: Timer?

    init(prefs: Prefs,
         streak: StreakStore,
         resolveVault: @escaping () -> String?,
         onOpen: @escaping () -> Void) {
        self.prefs = prefs
        self.streak = streak
        self.resolveVault = resolveVault
        self.onOpen = onOpen
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func start() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        reschedule()
        // 절전 복귀 시 재예약 (Timer 는 sleep 동안 안 깸)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(reschedule),
            name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc func reschedule() {
        timer?.invalidate()
        timer = nil
        guard prefs.reminderEnabled else { return }
        let fire = ReminderLogic.nextFire(after: Date(),
                                          hour: prefs.reminderHour,
                                          minute: prefs.reminderMinute)
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            self?.fire()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func fire() {
        streak.refresh(vault: resolveVault())
        if ReminderLogic.shouldRemind(enabled: prefs.reminderEnabled, wroteToday: streak.wroteToday) {
            post()
        }
        reschedule()  // 다음날
    }

    private func post() {
        let content = UNMutableNotificationContent()
        content.title = "오늘의 회고"
        content.body = "아직 오늘 기록이 없어요. 한 줄 어때요?"
        let req = UNNotificationRequest(identifier: "daily-reminder",
                                        content: content, trigger: nil) // 즉시 전달
        UNUserNotificationCenter.current().add(req)
    }

    // 탭 → 팝오버 열기
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        onOpen()
        completionHandler()
    }

    // 포그라운드여도 배너 표시
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
```

- [ ] **Step 2: 빌드 확인 (와이어링은 Task 6에서)**

Run: `swift build`
Expected: 컴파일 성공. (아직 AppDelegate가 ReminderScheduler를 생성하지 않으므로 런타임 동작은 Task 6 후 QA)

- [ ] **Step 3: Commit**

```bash
git add Sources/ObsidianJournal/ReminderScheduler.swift
git commit -m "feat: ReminderScheduler — 알림 권한 + 인앱 타이머 + 스마트 스킵"
```

---

### Task 6: AppDelegate — 우클릭 메뉴 · 메뉴바 배지 · 알림 와이어링

상태아이콘 좌클릭=팝오버 유지, 우클릭=메뉴(열기/연속/이번달/알림 프리셋/종료). 메뉴바 배지(🔥N). StreakStore·ReminderScheduler 생성·연결. 저장 후 배지 갱신. 알림 탭→팝오버.

**Files:**
- Modify: `Sources/ObsidianJournal/AppDelegate.swift`

**Interfaces:**
- Consumes: `StreakStore`, `Prefs`, `ReminderScheduler`, `JournalStore` (JournalCore)
- Produces: `AppDelegate`에 `func refreshStreak()` (Task 7의 JournalView onSaved/streakProvider가 사용), `private let streak: StreakStore` 공유 인스턴스

- [ ] **Step 1: import 및 프로퍼티 추가**

`AppDelegate.swift` 최상단 import 블록에 추가:

```swift
import JournalCore
```

클래스 프로퍼티(기존 `hotKeyRef` 아래)에 추가:

```swift
    private let prefs = Prefs()
    private let streak = StreakStore()
    private var scheduler: ReminderScheduler!
```

- [ ] **Step 2: 좌/우클릭 분기 + 초기 streak/스케줄러 와이어링**

`applicationDidFinishLaunching` 안에서 3곳을 수정한다. (현재 메서드 흐름: 버튼 설정 → popover 설정 → `registerHotKey()` 호출)

**(2-1) 버튼 블록 교체** — 기존 `if let button = statusItem.button { ... }` 블록 전체를 좌·우클릭 모두 받도록 교체:

```swift
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "square.and.pencil",
                                   accessibilityDescription: "회고")
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
```

**(2-2) contentViewController 블록 교체** — 기존:

```swift
        popover.contentViewController = NSHostingController(
            rootView: JournalView(onSaved: { [weak self] in self?.closePopover() })
        )
```

를 streakProvider 주입 + 저장 후 배지 갱신으로 교체:

```swift
        popover.contentViewController = NSHostingController(
            rootView: JournalView(
                onSaved: { [weak self] in self?.closePopover(); self?.refreshStreak() },
                streakProvider: { [weak self] in self?.streakSnapshot() ?? (0, []) }
            )
        )
```

**(2-3) `registerHotKey()` 호출 다음 줄(메서드 끝)에 초기 배지 + 스케줄러 추가:**

```swift
        refreshStreak()

        scheduler = ReminderScheduler(
            prefs: prefs,
            streak: streak,
            resolveVault: { JournalStore.resolveVault() },
            onOpen: { [weak self] in self?.showPopover() })
        scheduler.start()
```

> `closePopover()` / `showPopover()` 는 기존 private 메서드 재사용.

- [ ] **Step 3: 클릭 분기·배지·스냅샷·메뉴 액션 메서드 추가**

클래스 내(예: `registerHotKey` 아래)에 추가:

```swift
    @objc func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else {
            togglePopover()
        }
    }

    func refreshStreak() {
        streak.refresh(vault: JournalStore.resolveVault())
        statusItem.button?.title = streak.currentStreak >= 1 ? " \(streak.currentStreak)" : ""
    }

    private func streakSnapshot() -> (Int, Set<Date>) {
        streak.refresh(vault: JournalStore.resolveVault())
        return (streak.currentStreak, streak.journaledDates)
    }

    private func showMenu() {
        refreshStreak()
        let menu = buildMenu()
        if let button = statusItem.button {
            menu.popUp(positioning: nil,
                       at: NSPoint(x: 0, y: button.bounds.height + 4),
                       in: button)
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let open = NSMenuItem(title: "회고 열기", action: #selector(togglePopover), keyEquivalent: "j")
        open.keyEquivalentModifierMask = [.command, .option]   // ⌥⌘J 표시 (인지)
        open.target = self
        menu.addItem(open)

        menu.addItem(.separator())

        let streakItem = NSMenuItem(title: "🔥 연속 \(streak.currentStreak)일", action: nil, keyEquivalent: "")
        streakItem.isEnabled = false
        menu.addItem(streakItem)

        let monthItem = NSMenuItem(title: "📓 이번 달 \(journaledThisMonth())일 기록", action: nil, keyEquivalent: "")
        monthItem.isEnabled = false
        menu.addItem(monthItem)

        menu.addItem(.separator())

        let reminder = NSMenuItem(title: "저녁 알림", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for hour in [20, 21, 22] {
            let it = NSMenuItem(title: String(format: "%02d:00", hour),
                                action: #selector(setReminderTime(_:)), keyEquivalent: "")
            it.target = self
            it.tag = hour
            it.state = (prefs.reminderEnabled && prefs.reminderHour == hour) ? .on : .off
            sub.addItem(it)
        }
        let off = NSMenuItem(title: "끄기", action: #selector(disableReminder), keyEquivalent: "")
        off.target = self
        off.state = prefs.reminderEnabled ? .off : .on
        sub.addItem(off)
        reminder.submenu = sub
        menu.addItem(reminder)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        return menu
    }

    private func journaledThisMonth() -> Int {
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        return streak.journaledDates.filter {
            let c = cal.dateComponents([.year, .month], from: $0)
            return c.year == now.year && c.month == now.month
        }.count
    }

    @objc private func setReminderTime(_ sender: NSMenuItem) {
        prefs.reminderEnabled = true
        prefs.reminderHour = sender.tag
        prefs.reminderMinute = 0
        scheduler.reschedule()
    }

    @objc private func disableReminder() {
        prefs.reminderEnabled = false
        scheduler.reschedule()
    }
```

- [ ] **Step 4: 빌드 확인**

Run: `swift build`
Expected: 성공. (JournalView가 아직 `streakProvider` 파라미터를 안 받으면 에러 — Task 7과 함께 완성되므로, 이 Task에서 Step 2의 JournalView 호출은 Task 7 시그니처를 가정. 만약 단독 빌드가 필요하면 Task 7을 먼저 적용하거나 두 Task를 한 커밋으로 묶어도 됨.)

> 실행 순서 권고: **Task 6과 Task 7을 연속으로** 적용하고 한 번에 빌드. 둘은 `JournalView` 시그니처로 맞물린다.

- [ ] **Step 5: Commit** (Task 7 직후 함께 빌드·QA 후 커밋해도 됨)

```bash
git add Sources/ObsidianJournal/AppDelegate.swift
git commit -m "feat: 우클릭 메뉴·메뉴바 배지·알림 스케줄러 와이어링"
```

---

### Task 7: JournalView — streak 배지 · 미니 히트맵 · 단축키 힌트

팝오버 헤더에 🔥배지, 하단에 최근 8주 히트맵, 푸터에 ⌥⌘J 힌트. 열릴 때 streak 스냅샷을 provider로 받아 표시.

**Files:**
- Modify: `Sources/ObsidianJournal/JournalView.swift`

**Interfaces:**
- Consumes: `streakProvider: () -> (Int, Set<Date>)` (AppDelegate가 주입)
- Produces: `JournalView(onSaved:streakProvider:)` 생성자

- [ ] **Step 1: 프로퍼티/상태 추가**

`JournalView` 상단(기존 `var onSaved` 옆)에:

```swift
    var streakProvider: () -> (Int, Set<Date>) = { (0, []) }
```

`@State` 묶음에 추가:

```swift
    @State private var streakCount = 0
    @State private var journaledDates: Set<Date> = []
```

- [ ] **Step 2: 헤더에 streak 배지 추가**

헤더 `HStack` 의 날짜 `Text(dateLabel)` 다음에 배지 삽입:

```swift
                Text(dateLabel).font(.headline)
                if streakCount >= 1 {
                    Text("🔥\(streakCount)일")
                        .font(.subheadline).foregroundStyle(.orange)
                }
                Spacer()
```

- [ ] **Step 3: 히트맵 뷰 + 헬퍼 추가**

`body` 의 TextEditor 블록과 저장 `HStack` 사이에 삽입:

```swift
            VStack(alignment: .leading, spacing: 3) {
                Text("최근 8주").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    ForEach(Array(recentWeeks(8).enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 3) {
                            ForEach(week, id: \.self) { day in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(cellColor(day))
                                    .frame(width: 11, height: 11)
                                    .overlay(
                                        isToday(day)
                                        ? RoundedRectangle(cornerRadius: 2).stroke(Color.primary, lineWidth: 1)
                                        : nil
                                    )
                            }
                        }
                    }
                }
            }
```

`save()` 메서드 아래에 헬퍼 추가:

```swift
    private func recentWeeks(_ n: Int) -> [[Date]] {
        var cal = Calendar.current
        cal.firstWeekday = 2  // 월요일 시작
        let todayStart = cal.startOfDay(for: Date())
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: todayStart)
        let thisMonday = cal.date(from: comps)!
        var weeks: [[Date]] = []
        for w in stride(from: n - 1, through: 0, by: -1) {
            let monday = cal.date(byAdding: .day, value: -7 * w, to: thisMonday)!
            weeks.append((0..<7).map { cal.date(byAdding: .day, value: $0, to: monday)! })
        }
        return weeks
    }

    private func cellColor(_ day: Date) -> Color {
        let start = Calendar.current.startOfDay(for: day)
        if journaledDates.contains(start) { return .accentColor }
        if start > Calendar.current.startOfDay(for: Date()) { return .clear }  // 미래
        return Color.secondary.opacity(0.15)
    }

    private func isToday(_ day: Date) -> Bool {
        Calendar.current.isDate(day, inSameDayAs: Date())
    }
```

- [ ] **Step 4: 단축키 힌트 + onAppear 스냅샷**

저장 `HStack` 의 맨 앞(저장 버튼 `Spacer()` 앞)에 힌트 추가:

```swift
            HStack {
                Text("⌥⌘J 로 빠르게 열기")
                    .font(.caption2).foregroundStyle(.tertiary)
                if savedFlash {
                    Label("저장됨", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green).transition(.opacity)
                }
                Spacer()
                Button(action: save) { Text("저장  ⌘↵") }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
```

기존 `.onAppear { editorFocused = true }` 를 교체:

```swift
        .onAppear {
            editorFocused = true
            let snap = streakProvider()
            streakCount = snap.0
            journaledDates = snap.1
        }
```

- [ ] **Step 5: 빌드 + 전체 테스트**

Run: `swift build && swift test`
Expected: 빌드 성공 + 전체 XCTest PASS

- [ ] **Step 6: 수동 QA (GUI/알림)**

```bash
./package.sh && ./autostart.sh
```
확인:
1. 메뉴바 아이콘에 streak 숫자(오늘 vault에 mood:: 있는 연속일).
2. 좌클릭 → 팝오버: 헤더 🔥배지, 하단 8주 히트맵(오늘 칸 테두리), 푸터 "⌥⌘J" 힌트.
3. 일기 저장 → 닫힘 + 배지/히트맵 즉시 갱신(다시 열어 확인).
4. 우클릭 → 메뉴: "회고 열기 ⌥⌘J", 연속/이번달, "저녁 알림 ▸ 20/21/22시·끄기"(현재값 체크), 종료.
5. 알림 시각을 가까운 시각으로 바꿔 1~2분 뒤 알림 수신(오늘 안 쓴 상태에서) → 탭하면 팝오버. 이미 쓴 상태면 안 옴.

- [ ] **Step 7: Commit**

```bash
git add Sources/ObsidianJournal/JournalView.swift
git commit -m "feat: 팝오버 streak 배지·미니 히트맵·단축키 힌트"
```

---

### Task 8: README · 배포 스크립트 확인 · 최종 통합 검증

신규 기능을 README에 반영하고, 멀티타깃 구조에서 배포 스크립트가 그대로 동작하는지 확인.

**Files:**
- Modify: `README.md`
- (검증만) `package.sh`, `release.sh`, `autostart.sh`

- [ ] **Step 1: README 기능 섹션 갱신**

`README.md` 의 "## 기능" 목록에 항목 추가(기존 항목 아래):

```markdown
- **연속기록(streak) + 최근 8주 히트맵** — vault의 `mood::` 마커에서 도출(별도 상태 없음), 메뉴바 배지로 상시 표시
- **스마트 저녁 알림** — 기본 21:00, 그날 이미 썼으면 스킵. 우클릭 메뉴에서 20/21/22시·끄기 선택
- **단축키 인지** — `⌥⌘J` 를 팝오버·메뉴에 노출
```

"## 구조" 표에 행 추가:

```markdown
| `Sources/JournalCore/*.swift` | 테스트 가능한 순수 로직 (vault 해석·append·streak·알림 판정·설정) |
| `Sources/ObsidianJournal/ReminderScheduler.swift` | 알림 권한 + 인앱 타이머 |
```

"쓰기 로직 검증" 코드블록 아래에 추가:

```markdown
전체 로직 테스트:

​```bash
swift test
​```
```

- [ ] **Step 2: 배포 스크립트 경로 불변 검증**

Run: `./package.sh && ~/Applications/회고.app/Contents/MacOS/ObsidianJournal --resolve`
Expected: vault 경로 출력 (멀티타깃 후에도 product 경로/이름 동일 확인)

Run: `./release.sh 1.1.0 2>&1 | tail -2`
Expected: `dist/obsidian-journal-v1.1.0-macos-universal.zip` 생성, `lipo -archs` 에 `x86_64 arm64`

- [ ] **Step 3: 전체 회귀**

Run: `swift test && swift build -c release && JOURNAL_VAULT=/tmp/t8 .build/release/ObsidianJournal --selftest`
Expected: XCTest 전체 PASS + `RESULT: PASS ✅`

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: README 에 v1.1 습관 기능 반영"
```

---

## 실행 순서 메모

- Task 1 → 4: 순수 로직, 각자 독립 TDD.
- Task 5 → 7: AppKit/SwiftUI. **Task 6·7은 `JournalView` 시그니처로 맞물리므로 연속 적용 후 함께 빌드/QA** 권장.
- Task 8: 문서·배포 검증.
- v1.1 배포는 `release.sh 1.1.0` + `gh release create v1.1.0`(기존 절차) — 계획 범위 밖(사용자 트리거).
