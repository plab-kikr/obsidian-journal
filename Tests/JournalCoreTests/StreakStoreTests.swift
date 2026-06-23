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
