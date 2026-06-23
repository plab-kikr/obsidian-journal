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
