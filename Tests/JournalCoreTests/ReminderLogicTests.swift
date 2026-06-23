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
