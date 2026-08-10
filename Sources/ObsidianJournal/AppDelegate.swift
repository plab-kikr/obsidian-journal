import AppKit
import SwiftUI
import Carbon.HIToolbox
import JournalCore

/// 메뉴바 아이콘 + 전역 단축키(⌥⌘J)로 SwiftUI 일기 팝오버를 띄운다.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var hotKeyRef: EventHotKeyRef?
    private let prefs = Prefs()
    private let streak = StreakStore()
    private let clock = TodayClock()
    private var scheduler: ReminderScheduler!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "square.and.pencil",
                                   accessibilityDescription: "회고")
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 380, height: 400)
        popover.contentViewController = NSHostingController(
            rootView: JournalView(
                clock: clock,
                onSaved: { [weak self] in self?.closePopover(); self?.refreshStreak() },
                streakProvider: { [weak self] in self?.streakSnapshot() ?? (0, []) }
            )
        )

        registerHotKey()

        refreshStreak()

        scheduler = ReminderScheduler(
            prefs: prefs,
            streak: streak,
            resolveVault: { JournalStore.resolveVault() },
            onOpen: { [weak self] in self?.showPopover() })
        scheduler.start()
    }

    @objc func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        clock.refresh()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    // MARK: - 전역 단축키 ⌥⌘J (Carbon — 접근성 권한 불필요)

    private func registerHotKey() {
        let hotKeyID = EventHotKeyID(signature: 0x484A524E /* "HJRN" */, id: 1)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                (NSApp.delegate as? AppDelegate)?.togglePopover()
            }
            return noErr
        }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_J),
                            UInt32(cmdKey | optionKey),
                            hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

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
}
