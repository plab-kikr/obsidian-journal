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
