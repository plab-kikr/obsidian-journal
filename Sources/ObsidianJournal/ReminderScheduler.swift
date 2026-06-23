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
