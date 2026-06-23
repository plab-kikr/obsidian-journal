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
