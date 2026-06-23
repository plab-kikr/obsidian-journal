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
